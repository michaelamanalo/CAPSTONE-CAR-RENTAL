import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import PageHeader from '../components/PageHeader';
import {
  approveBooking, cancelBooking, createBookingCustomer, createStaffBooking, getBookingEngineStatus, getBookings,
  getStaffBookingDetails, getStaffBookings, getVehicleAvailability, getVehicles,
  pickupBooking, rejectBooking, returnBooking, searchBookingCustomers,
} from '../services/api';
import { normalizeBooking, normalizeVehicle } from '../services/normalize';
import { isDemoMode } from '../services/demoMode';
import BookingRouteHistory from '../components/bookings/BookingRouteHistory';
import BookingGeofenceAssignment from '../components/bookings/BookingGeofenceAssignment';
import './Bookings.css';

const PAGE_SIZE = 50;
const TABS = [
  { id: 'requests', label: 'Booking Requests', status: 'Pending' },
  { id: 'walkIn', label: 'Add Walk-in Booking' },
  { id: 'confirmed', label: 'Confirmed Bookings', status: 'Approved' },
  { id: 'renting', label: 'Currently Renting', status: 'Active' },
  { id: 'history', label: 'Booking History' },
];

function savedView() {
  try { return JSON.parse(window.sessionStorage.getItem('gfleet-bookings-view') || '{}'); } catch { return {}; }
}

function manilaMillis(value) {
  if (!value) return NaN;
  if (typeof value === 'string' && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?$/.test(value)) {
    const [datePart, timePart] = value.split('T');
    const [year, month, day] = datePart.split('-').map(Number);
    const [hour, minute, second = '0'] = timePart.split(':');
    return Date.UTC(year, month - 1, day, Number(hour), Number(minute), Number(second)) - 8 * 60 * 60 * 1000;
  }
  return new Date(value).getTime();
}

function localDate(value) {
  if (!value) return 'Not available';
  const date = new Date(manilaMillis(value));
  return Number.isFinite(date.getTime())
    ? new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' }).format(date)
    : 'Not available';
}

function isOverdue(row) {
  return row?.status === 'active' && !row.actualReturnAt && Number.isFinite(manilaMillis(row.end)) && manilaMillis(row.end) < Date.now();
}

function fallbackPage(data, { demoMode, tab, status, page }) {
  let resultRows = data.map(normalizeBooking);
  if (!demoMode) return { rows: resultRows, total: null };
  // Demo getBookings returns its full seed set and ignores server filters/offsets.
  if (tab === 'history') resultRows = resultRows.filter(row => ['completed', 'cancelled'].includes(row.status));
  else if (status) resultRows = resultRows.filter(row => row.status === status.toLowerCase());
  resultRows.sort((a, b) => manilaMillis(b.start) - manilaMillis(a.start));
  return { rows: resultRows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE), total: resultRows.length };
}

function bookingStatus(row) {
  return ({ pending: 'Pending', approved: 'Approved', active: 'Active', completed: 'Completed', cancelled: 'Cancelled' })[row.status] || row.status || 'Unavailable';
}

function toManilaTimestamp(date, time) {
  return date && time ? `${date}T${time.length === 5 ? `${time}:00` : time}` : '';
}

function idempotencyKey() {
  if (window.crypto?.randomUUID) return window.crypto.randomUUID();
  return `booking-${Date.now()}-${Math.random().toString(36).slice(2, 14)}`;
}

export default function Bookings() {
  const [tab, setTab] = useState(() => TABS.some(item => item.id === savedView().tab) ? savedView().tab : 'requests');
  const [search, setSearch] = useState(() => savedView().search || '');
  const [historyStatus, setHistoryStatus] = useState(() => savedView().historyStatus || '');
  const [dateFrom, setDateFrom] = useState(() => savedView().dateFrom || '');
  const [dateTo, setDateTo] = useState(() => savedView().dateTo || '');
  const [customerFilter, setCustomerFilter] = useState(() => savedView().customerFilter || '');
  const [vehicleFilter, setVehicleFilter] = useState(() => savedView().vehicleFilter || '');
  const [page, setPage] = useState(() => Number.isSafeInteger(savedView().page) && savedView().page >= 0 ? savedView().page : 0);
  const [rows, setRows] = useState([]);
  const [total, setTotal] = useState(null);
  const [hasStaffList, setHasStaffList] = useState(true);
  const [statusReady, setStatusReady] = useState(false);
  const [engineEnabled, setEngineEnabled] = useState(false);
  const [geofenceEnabled, setGeofenceEnabled] = useState(false);
  const [gpsMonitoringOperational, setGpsMonitoringOperational] = useState(false);
  const [customerCreateReady, setCustomerCreateReady] = useState(false);
  const [engineMessage, setEngineMessage] = useState('Booking transactions are disabled until the booking engine is enabled.');
  const [vehicles, setVehicles] = useState([]);
  const [loadState, setLoadState] = useState('loading');
  const [error, setError] = useState('');
  const [selected, setSelected] = useState(null);
  const [details, setDetails] = useState(null);
  const [detailsError, setDetailsError] = useState('');
  const [geofenceReady, setGeofenceReady] = useState(false);
  const [geofencePanelOpen, setGeofencePanelOpen] = useState(false);
  const [actionBusy, setActionBusy] = useState(false);
  const [actionError, setActionError] = useState('');
  const [actionMessage, setActionMessage] = useState('');
  const [reason, setReason] = useState('');
  const [cancelReason, setCancelReason] = useState('');
  const [walkInStep, setWalkInStep] = useState(0);
  const [customers, setCustomers] = useState([]);
  const [customerSearch, setCustomerSearch] = useState('');
  const [customerMode, setCustomerMode] = useState('existing');
  const [newCustomerName, setNewCustomerName] = useState('');
  const [newCustomerEmail, setNewCustomerEmail] = useState('');
  const [newCustomerPhone, setNewCustomerPhone] = useState('');
  const [creatingCustomer, setCreatingCustomer] = useState(false);
  const [customerCreatedMessage, setCustomerCreatedMessage] = useState('');
  const [customerId, setCustomerId] = useState('');
  const [vehicleId, setVehicleId] = useState('');
  const [startDate, setStartDate] = useState('');
  const [startTime, setStartTime] = useState('09:00');
  const [endDate, setEndDate] = useState('');
  const [endTime, setEndTime] = useState('09:00');
  const [availability, setAvailability] = useState(null);
  const [walkInError, setWalkInError] = useState('');
  const [creating, setCreating] = useState(false);
  const attemptRef = useRef({ signature: '', key: '' });
  const tabRefs = useRef({});
  const closeButtonRef = useRef(null);
  const returnFocusRef = useRef(null);
  const reportGeofenceReadiness = useCallback(ready => setGeofenceReady(ready), []);

  useEffect(() => {
    window.sessionStorage.setItem('gfleet-bookings-view', JSON.stringify({ tab, search, historyStatus, dateFrom, dateTo, customerFilter, vehicleFilter, page }));
  }, [tab, search, historyStatus, dateFrom, dateTo, customerFilter, vehicleFilter, page]);

  useEffect(() => {
    if (!selected) {
      returnFocusRef.current?.focus();
      return undefined;
    }
    closeButtonRef.current?.focus();
    const panel = document.querySelector('.booking-detail-panel');
    const onKeyDown = event => {
      if (event.key === 'Escape') { event.preventDefault(); setSelected(null); return; }
      if (event.key !== 'Tab' || !panel) return;
      const focusable = [...panel.querySelectorAll('button:not(:disabled), input:not(:disabled), select:not(:disabled), a[href]')];
      if (!focusable.length) return;
      const first = focusable[0];
      const last = focusable[focusable.length - 1];
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
    };
    document.addEventListener('keydown', onKeyDown);
    return () => { document.removeEventListener('keydown', onKeyDown); returnFocusRef.current?.focus(); };
  }, [selected]);

  const selectedTab = TABS.find(item => item.id === tab) || TABS[0];
  const effectiveStatus = tab === 'history' ? historyStatus : selectedTab.status;
  const filters = useMemo(() => ({
    limit: PAGE_SIZE, offset: page * PAGE_SIZE, status: effectiveStatus, search: hasStaffList ? search.trim() : '',
    date_from: tab === 'history' ? dateFrom : '', date_to: tab === 'history' ? dateTo : '',
    customer_id: tab === 'history' ? customerFilter : '', vehicle_id: tab === 'history' ? vehicleFilter : '',
  }), [page, effectiveStatus, search, hasStaffList, tab, dateFrom, dateTo, customerFilter, vehicleFilter]);

  const refreshStatus = useCallback(async () => {
    const result = await getBookingEngineStatus();
    if (result.success) {
      setStatusReady(result.data?.staff_rpcs_ready === true);
      setCustomerCreateReady(result.data?.customer_create_ready === true);
      setGeofenceEnabled(result.data?.geofence_enabled === true);
      setGpsMonitoringOperational(result.data?.gps_monitoring_operational === true);
      const nodeEnabled = result.data?.node_enabled === true;
      const databaseEnabled = result.data?.database_enabled === true;
      const staffRpcsReady = result.data?.staff_rpcs_ready === true;
      const active = nodeEnabled && databaseEnabled && staffRpcsReady;
      const disabledReasons = [
        !nodeEnabled && 'the backend transaction switch is off',
        !databaseEnabled && 'the database booking engine is off',
        !staffRpcsReady && 'required booking write RPCs are unavailable',
      ].filter(Boolean);
      setEngineEnabled(active);
      setEngineMessage(active ? '' : `Booking transactions are disabled because ${disabledReasons.join(' and ')}. Staff booking reads remain available; walk-in customer registration is controlled separately by its RPC capability.`);
    } else {
      setStatusReady(false);
      setCustomerCreateReady(false);
      setEngineEnabled(false);
      setGeofenceEnabled(false);
      setGpsMonitoringOperational(false);
      setEngineMessage(`${result.error?.message || 'Booking engine status is unavailable.'} Booking transactions remain disabled; staff booking reads remain available.`);
    }
  }, []);

  const refreshRows = useCallback(async () => {
    if (tab === 'walkIn') return;
    setLoadState('loading');
    setError('');
    const result = hasStaffList ? await getStaffBookings(filters) : await getBookings(filters);
    if (result.success && Array.isArray(result.data)) {
      // Keep the selected route mode stable after an RPC fallback.
      const pageData = hasStaffList
        ? { rows: result.data.map(normalizeBooking), total: Number.isFinite(result.meta?.total_count) ? result.meta.total_count : null }
        : fallbackPage(result.data, { demoMode: isDemoMode, tab, status: effectiveStatus, page });
      setTotal(pageData.total);
      setRows(pageData.rows);
      setLoadState('loaded');
      return;
    }
    const canUseLegacyList = ['RPC_UNAVAILABLE', 'NOT_FOUND'].includes(result.error?.code);
    let fallbackError;
    if (hasStaffList && canUseLegacyList) {
      const fallback = await getBookings({ limit: PAGE_SIZE, offset: page * PAGE_SIZE, status: effectiveStatus });
      if (fallback.success && Array.isArray(fallback.data)) {
        const pageData = fallbackPage(fallback.data, { demoMode: isDemoMode, tab, status: effectiveStatus, page });
        setHasStaffList(false);
        setTotal(pageData.total);
        setRows(pageData.rows);
        setLoadState('loaded');
        return;
      }
      fallbackError = fallback.error;
    }
    setRows([]);
    setLoadState('error');
    setError(fallbackError?.message || result.error?.message || 'Bookings could not be loaded.');
  }, [tab, hasStaffList, filters, page, effectiveStatus]);

  useEffect(() => {
    refreshStatus();
    const timer = window.setInterval(refreshStatus, 30000);
    return () => window.clearInterval(timer);
  }, [refreshStatus]);
  useEffect(() => { getVehicles().then(result => { if (result.success && Array.isArray(result.data)) setVehicles(result.data.map(normalizeVehicle)); }); }, []);
  useEffect(() => { refreshRows(); }, [refreshRows]);

  useEffect(() => {
    if (!selected) { setDetails(null); setDetailsError(''); return; }
    let live = true;
    setGeofenceReady(false);
    setGeofencePanelOpen(false);
    setDetails(null);
    setDetailsError('');
    getStaffBookingDetails(selected.id).then(result => {
      if (!live) return;
      if (result.success && result.data?.booking) setDetails(result.data);
      else setDetailsError(result.error?.message || 'Extended booking details are unavailable.');
    });
    return () => { live = false; };
  }, [selected]);

  const visibleRows = useMemo(() => {
    const needle = search.trim().toLowerCase();
    return rows.filter(row => !needle || [row.id, row.customer, row.vehicleName, row.vehiclePlate].some(value => String(value || '').toLowerCase().includes(needle)));
  }, [rows, search]);

  const onTabKeyDown = event => {
    const index = TABS.findIndex(item => item.id === tab);
    let next;
    if (event.key === 'ArrowRight') next = (index + 1) % TABS.length;
    if (event.key === 'ArrowLeft') next = (index - 1 + TABS.length) % TABS.length;
    if (event.key === 'Home') next = 0;
    if (event.key === 'End') next = TABS.length - 1;
    if (next !== undefined) {
      event.preventDefault();
      const nextTab = TABS[next].id;
      setTab(nextTab);
      setPage(0);
      tabRefs.current[nextTab]?.focus();
    }
  };

  const changeFilter = setter => event => { setter(event.target.value); setPage(0); };

  async function runAction(action) {
    if (!selected || actionBusy || !engineEnabled) return;
    if (action === 'reject' && !reason.trim()) { setActionError('Enter a rejection reason before rejecting this request.'); return; }
    if (!window.confirm(`Confirm ${action} for booking ${selected.id}?`)) return;
    setActionBusy(true); setActionError('');
    const result = action === 'approve' ? await approveBooking(selected.id)
      : action === 'reject' ? await rejectBooking(selected.id, reason.trim())
        : action === 'cancel' ? await cancelBooking(selected.id, cancelReason.trim() || undefined)
          : action === 'pickup' ? await pickupBooking(selected.id) : await returnBooking(selected.id);
    if (!result.success) {
      setActionError(result.error?.message || 'The booking could not be changed.');
      setActionBusy(false);
      return;
    }
    const actionLabel = ({ approve: 'approved', reject: 'rejected', cancel: 'cancelled', pickup: 'pickup recorded', return: 'return recorded' })[action];
    setActionMessage(`Booking ${actionLabel} successfully.`);
    setSelected(null); setReason(''); setCancelReason(''); setActionBusy(false);
    await refreshRows();
  }

  async function lookUpCustomers(value) {
    setCustomerSearch(value);
    setCustomerId('');
    setCustomers([]);
    if (!statusReady || value.trim().length < 2) return;
    const result = await searchBookingCustomers(value.trim());
    if (result.success && Array.isArray(result.data)) setCustomers(result.data);
    else setWalkInError(result.error?.message || 'Customer search is unavailable.');
  }

  async function registerWalkInCustomer() {
    if (!customerCreateReady || !newCustomerName.trim() || newCustomerPhone.trim().length < 7 || creatingCustomer) return;
    setCreatingCustomer(true); setWalkInError(''); setCustomerCreatedMessage('');
    const result = await createBookingCustomer({ name: newCustomerName.trim(), email: newCustomerEmail.trim(), phone_number: newCustomerPhone.trim() });
    if (!result.success || !result.data?.customer_id) {
      setWalkInError(result.error?.message || 'Customer profile could not be created.');
    } else {
      setCustomerId(result.data.customer_id);
      setCustomerSearch(result.data.name || newCustomerName.trim());
      setCustomerMode('existing');
      setCustomerCreatedMessage('Walk-in customer profile created and selected. It is not linked to a sign-in account.');
    }
    setCreatingCustomer(false);
  }

  async function checkAvailability() {
    const start = toManilaTimestamp(startDate, startTime);
    const end = toManilaTimestamp(endDate, endTime);
    if (!vehicleId || !start || !end) { setAvailability(null); return; }
    const result = await getVehicleAvailability(vehicleId, start, end);
    setAvailability(result.success ? result.data?.available : null);
  }

  async function createWalkIn() {
    if (!engineEnabled) return;
    const start = toManilaTimestamp(startDate, startTime);
    const end = toManilaTimestamp(endDate, endTime);
    if (!customerId || !vehicleId || !start || !end || !validWalkInInterval) { setWalkInError('Choose an existing customer, vehicle, and a rental interval of at least one day.'); return; }
    const signature = [customerId, vehicleId, start, end].join('|');
    if (attemptRef.current.signature !== signature) attemptRef.current = { signature, key: idempotencyKey() };
    setCreating(true); setWalkInError('');
    const result = await createStaffBooking({ customer_id: customerId, vehicle_id: vehicleId, start_date: start, end_date: end }, attemptRef.current.key);
    if (!result.success) setWalkInError(result.error?.message || 'Booking was not created. Retry with the same details to safely reuse the request key.');
    else { setWalkInError('Booking request created as Pending.'); setTab('requests'); setPage(0); await refreshRows(); }
    setCreating(false);
  }

  const currentBooking = details?.booking ? normalizeBooking(details.booking) : selected;
  const currentStatus = currentBooking?.status;
  const customer = details?.customer;
  const vehicle = details?.vehicle;
  const supportsPrevious = page > 0;
  const supportsNext = total === null ? rows.length === PAGE_SIZE : (page + 1) * PAGE_SIZE < total;
  const walkInStart = toManilaTimestamp(startDate, startTime);
  const walkInEnd = toManilaTimestamp(endDate, endTime);
  const validWalkInInterval = Number.isFinite(manilaMillis(walkInStart)) && Number.isFinite(manilaMillis(walkInEnd))
    && manilaMillis(walkInEnd) - manilaMillis(walkInStart) >= 86400000;

  return <main className="bookings-page">
    <PageHeader title="Bookings" description="Review booking requests, manage rental transitions, and check booking history." />
    {engineMessage && <div className="bookings-engine-note" role="status">{engineMessage}</div>}
    <div className="bookings-tabs" role="tablist" aria-label="Booking management" onKeyDown={onTabKeyDown}>
      {TABS.map(item => <button key={item.id} ref={node => { tabRefs.current[item.id] = node; }} id={`booking-tab-${item.id}`} className={`bookings-tab${tab === item.id ? ' is-active' : ''}`} type="button" role="tab" aria-selected={tab === item.id} aria-controls={`booking-panel-${item.id}`} tabIndex={tab === item.id ? 0 : -1} onClick={() => { setTab(item.id); setPage(0); }}>{item.label}</button>)}
    </div>
    {TABS.filter(item => item.id !== tab).map(item => <div key={item.id} id={`booking-panel-${item.id}`} role="tabpanel" aria-labelledby={`booking-tab-${item.id}`} hidden />)}
    <section className="bookings-panel" id={`booking-panel-${tab}`} role="tabpanel" aria-labelledby={`booking-tab-${tab}`}>
      {tab === 'walkIn' ? <div className="walkin-workflow">
        <div className="walkin-heading"><div><span className="bookings-kicker">STAFF ASSISTED</span><h2>Add walk-in booking</h2><p>Create a Pending request for an existing customer or a new walk-in profile.</p></div><span className="walkin-lock">{engineEnabled ? 'READY' : 'DISABLED'}</span></div>
        <ol className="walkin-steps" aria-label="Walk-in booking steps">{['Customer Information', 'Booking Details', 'Review & Create'].map((label, index) => <li key={label} className={walkInStep === index ? 'is-current' : walkInStep > index ? 'is-complete' : ''}><span>{index + 1}</span>{label}</li>)}</ol>
        {walkInStep === 0 && <div className="walkin-form">
          <div className="walkin-actions"><button type="button" className="booking-secondary" aria-pressed={customerMode === 'existing'} onClick={() => setCustomerMode('existing')}>Existing customer</button><button type="button" className="booking-secondary" aria-pressed={customerMode === 'new'} onClick={() => setCustomerMode('new')}>New walk-in customer</button></div>
          {customerMode === 'existing' ? <><label>Search existing customer<input value={customerSearch} onChange={event => lookUpCustomers(event.target.value)} placeholder="Name, phone, or email" disabled={!statusReady} /></label><ul className="customer-results">{customers.map(item => <li key={item.customer_id}><button type="button" aria-pressed={customerId === item.customer_id} onClick={() => { setCustomerId(item.customer_id); setCustomerSearch(item.name || item.email || item.phone_number || 'Selected customer'); }}>{item.name || 'Name unavailable'} ? {item.phone_number || item.email || 'Contact unavailable'}</button></li>)}</ul></> : <>
            {customerCreateReady
              ? <p className="walkin-help">{engineEnabled ? 'Walk-in customer registration is available independently of booking transactions.' : 'Walk-in customer registration is available. Booking submission remains disabled while transactions are off.'}</p>
              : <p className="walkin-help">Walk-in customer registration is unavailable because its staff-authorized database RPC is unavailable.</p>}
            <label>Customer name<input value={newCustomerName} onChange={event => setNewCustomerName(event.target.value)} maxLength={120} /></label>
            <label>Contact number<input value={newCustomerPhone} onChange={event => setNewCustomerPhone(event.target.value)} maxLength={40} /></label>
            <label>Email (optional)<input type="email" value={newCustomerEmail} onChange={event => setNewCustomerEmail(event.target.value)} maxLength={254} /></label>
            <p className="walkin-help">This creates a walk-in profile without a sign-in identity. Later account linking requires separate identity verification.</p>
            <button type="button" className="booking-secondary" disabled={!customerCreateReady || newCustomerName.trim().length < 2 || newCustomerPhone.trim().length < 7 || creatingCustomer} onClick={registerWalkInCustomer}>{creatingCustomer ? 'Creating customer?' : 'Create and select customer'}</button>
          </>}
          {customerId && <p role="status">Selected customer: {customerSearch}</p>}
          {customerCreatedMessage && <p role="status" className="booking-success-message">{customerCreatedMessage}</p>}
          <button type="button" className="booking-primary" disabled={!customerId} onClick={() => setWalkInStep(1)}>Continue</button>
        </div>}
        {walkInStep === 1 && <div className="walkin-form"><label>Vehicle<select value={vehicleId} onChange={event => { setVehicleId(event.target.value); setAvailability(null); }}><option value="">Select a vehicle</option>{vehicles.map(item => <option key={item.id} value={item.id}>{item.model} · {item.plate} · {item.rate == null ? 'Rate unavailable' : `₱${item.rate}/day`}</option>)}</select></label><div className="walkin-dates"><label>Pickup date<input type="date" value={startDate} onChange={event => setStartDate(event.target.value)} /></label><label>Pickup time (Manila)<input type="time" value={startTime} onChange={event => setStartTime(event.target.value)} /></label><label>Return date<input type="date" value={endDate} onChange={event => setEndDate(event.target.value)} /></label><label>Return time (Manila)<input type="time" value={endTime} onChange={event => setEndTime(event.target.value)} /></label></div><button type="button" className="booking-secondary" disabled={!engineEnabled || !vehicleId || !validWalkInInterval} onClick={checkAvailability}>Check availability</button>{availability !== null && <p role="status">{availability ? 'Vehicle appears available for these dates.' : 'Vehicle appears unavailable for these dates.'} Availability is advisory; the database rechecks when creating.</p>}<p>Estimate: {(() => { const rate = vehicles.find(item => String(item.id) === vehicleId)?.rate; if (rate == null || !validWalkInInterval) return 'Unavailable'; const days = Math.max(1, Math.ceil((manilaMillis(walkInEnd) - manilaMillis(walkInStart)) / 86400000)); return `₱${(rate * days).toLocaleString('en-PH')} (${days} day${days === 1 ? '' : 's'}; final amount is set by the database)`; })()}</p><div className="walkin-actions"><button type="button" className="booking-secondary" onClick={() => setWalkInStep(0)}>Back</button><button type="button" className="booking-primary" disabled={!vehicleId || !validWalkInInterval} onClick={() => setWalkInStep(2)}>Review</button></div></div>}
        {walkInStep === 2 && <div className="walkin-form"><h3>Review &amp; Create</h3><dl><div><dt>Customer</dt><dd>{customerSearch || 'Not selected'}</dd></div><div><dt>Vehicle</dt><dd>{vehicles.find(item => String(item.id) === vehicleId)?.model || 'Not selected'}</dd></div><div><dt>Pickup</dt><dd>{toManilaTimestamp(startDate, startTime) || 'Not selected'} (Asia/Manila)</dd></div><div><dt>Return</dt><dd>{toManilaTimestamp(endDate, endTime) || 'Not selected'} (Asia/Manila)</dd></div><div><dt>Status</dt><dd>Pending after successful database creation</dd></div></dl><p className="walkin-help">The database calculates the final amount and verifies availability.</p><div className="walkin-actions"><button type="button" className="booking-secondary" onClick={() => setWalkInStep(1)}>Back</button><button type="button" className="booking-primary" disabled={!engineEnabled || creating} onClick={createWalkIn}>{creating ? 'Creating…' : 'Create booking request'}</button></div></div>}
        {walkInError && <p role="alert" className="booking-error">{walkInError}</p>}
        {!engineEnabled && walkInStep !== 2 && <button type="button" className="booking-primary walkin-disabled-create" disabled>Create booking request</button>}
      </div> : <>
        {actionMessage && <p role="status" className="booking-success-message">{actionMessage}</p>}
        <div className="booking-filters"><label className="booking-search">Search this page<input type="search" value={search} onChange={changeFilter(setSearch)} placeholder="Booking, customer, or vehicle" /></label>{tab === 'history' && <><label>Status<select value={historyStatus} onChange={changeFilter(setHistoryStatus)}><option value="">All history</option><option value="Completed">Completed</option><option value="Cancelled">Cancelled</option></select></label><label>From<input type="date" value={dateFrom} disabled={!hasStaffList} onChange={changeFilter(setDateFrom)} /></label><label>To<input type="date" value={dateTo} disabled={!hasStaffList} onChange={changeFilter(setDateTo)} /></label><label>Customer ID<input value={customerFilter} disabled={!hasStaffList} onChange={changeFilter(setCustomerFilter)} /></label><label>Vehicle ID<input value={vehicleFilter} disabled={!hasStaffList} onChange={changeFilter(setVehicleFilter)} /></label></>}</div>
        {tab === 'history' && !hasStaffList && <p className="booking-fallback-note">Date, customer, and vehicle filters need the staff list RPC and are disabled for this fallback page.</p>}
        {!hasStaffList && <p className="booking-fallback-note" role="status">Showing the narrow booking list. Customer, vehicle, and extended history fields are unavailable until the staff read RPC proposal is installed.</p>}
        {loadState === 'loading' && <p role="status" className="booking-state">Loading bookings…</p>}
        {loadState === 'error' && <p role="alert" className="booking-error">{error}</p>}
        {loadState === 'loaded' && visibleRows.length === 0 && <p role="status" className="booking-state">No bookings match these filters on this page.</p>}
        {loadState === 'loaded' && visibleRows.length > 0 && <div className="booking-table-wrap"><table className="booking-table"><thead><tr><th>Booking</th><th>Customer</th><th>Vehicle</th><th>Rental dates</th><th>Amount</th><th>Status</th><th><span className="sr-only">Details and geofence</span></th></tr></thead><tbody>{visibleRows.map(row => <tr key={row.id}><td>{row.id}</td><td>{row.customer || 'Customer details unavailable'}</td><td>{row.vehicleName || 'Vehicle details unavailable'}{row.vehiclePlate ? ` · ${row.vehiclePlate}` : ''}</td><td>{localDate(row.start)} – {localDate(row.end)}</td><td>{row.totalAmount == null ? 'Not provided' : `₱${Number(row.totalAmount).toLocaleString('en-PH')}`}</td><td><span className={`booking-status-badge status-${row.status}`}>{bookingStatus(row)}</span>{isOverdue(row) && <span className="booking-overdue">Overdue</span>}</td><td className="booking-row-actions"><button type="button" className="booking-link-button" onClick={event => { returnFocusRef.current = event.currentTarget; setSelected(row); setActionError(''); setReason(''); setCancelReason(''); }}>View</button>{tab === 'confirmed' && <button type="button" className="booking-link-button" onClick={event => { returnFocusRef.current = event.currentTarget; setSelected(row); setGeofencePanelOpen(true); setActionError(''); }}>Set Geofence</button>}</td></tr>)}</tbody></table></div>}
        <div className="bookings-pagination"><span>{total === null ? `Showing page ${page + 1}${rows.length === PAGE_SIZE ? ' · more results may be available' : ''}` : `Showing ${total === 0 ? 0 : page * PAGE_SIZE + 1}–${Math.min(total, (page + 1) * PAGE_SIZE)} of ${total}`}</span><div><button className="booking-secondary" type="button" disabled={!supportsPrevious || loadState === 'loading'} onClick={() => setPage(value => value - 1)}>Previous</button><button className="booking-secondary" type="button" disabled={!supportsNext || loadState === 'loading'} onClick={() => setPage(value => value + 1)}>Next</button></div></div>
      </>}</section>
    {selected && <div className="booking-detail-backdrop" role="presentation" onMouseDown={event => { if (event.target === event.currentTarget) setSelected(null); }}><section className="booking-detail-panel" role="dialog" aria-modal="true" aria-labelledby="booking-detail-title"><header><div><span className="bookings-kicker">BOOKING DETAILS</span><h2 id="booking-detail-title">{selected.id}</h2></div><button ref={closeButtonRef} type="button" className="booking-close" onClick={() => setSelected(null)} aria-label="Close booking details">×</button></header>{detailsError && <p role="status" className="booking-fallback-note">Extended details unavailable: {detailsError}</p>}<dl className="booking-detail-fields"><div><dt>Status</dt><dd>{bookingStatus(currentBooking || selected)}</dd></div><div><dt>Customer</dt><dd>{customer?.name || selected.customer || 'Customer details unavailable'}</dd></div><div><dt>Email</dt><dd>{customer?.email || selected.email || 'Not available'}</dd></div><div><dt>Phone</dt><dd>{customer?.phone_number || selected.phone || 'Not available'}</dd></div><div><dt>Vehicle</dt><dd>{vehicle?.name || selected.vehicleName || 'Vehicle details unavailable'}{(vehicle?.plate_number || selected.vehiclePlate) ? ` · ${vehicle?.plate_number || selected.vehiclePlate}` : ''}</dd></div><div><dt>Scheduled pickup</dt><dd>{localDate(selected.start)}</dd></div><div><dt>Scheduled return</dt><dd>{localDate(selected.end)}</dd></div><div><dt>Actual pickup</dt><dd>{localDate(details?.booking?.actual_pickup_at)}</dd></div><div><dt>Actual return</dt><dd>{localDate(details?.booking?.actual_return_at)}</dd></div><div><dt>Total</dt><dd>{selected.totalAmount == null ? 'Not provided' : `₱${Number(selected.totalAmount).toLocaleString('en-PH')}`}</dd></div><div><dt>Reason</dt><dd>{details?.booking?.rejection_reason || details?.booking?.cancellation_reason || 'Not available'}</dd></div></dl><h3>Status history</h3>{details?.status_history?.length ? <ol className="booking-history-list">{details.status_history.map((item, index) => <li key={`${item.new_status}-${index}`}>{item.previous_status || 'Created'} → {item.new_status}{item.reason ? ` · ${item.reason}` : ''}</li>)}</ol> : <p>Not available</p>}
      {['approved', 'active', 'completed'].includes(currentStatus) && <BookingGeofenceAssignment booking={details?.booking || selected} openInitially={geofencePanelOpen} onReadinessChange={reportGeofenceReadiness} gpsMonitoringOperational={gpsMonitoringOperational}/>}
      <BookingRouteHistory booking={details?.booking || null}/>
      {engineEnabled && !isDemoMode && <div className="booking-actions">{currentStatus === 'pending' && <><button type="button" className="booking-primary" disabled={actionBusy} onClick={() => runAction('approve')}>Approve</button><label>Rejection reason<input value={reason} onChange={event => setReason(event.target.value)} /></label><button type="button" className="booking-secondary" disabled={actionBusy || !reason.trim()} onClick={() => runAction('reject')}>Reject</button><label>Cancellation reason (optional)<input value={cancelReason} onChange={event => setCancelReason(event.target.value)} /></label><button type="button" className="booking-secondary" disabled={actionBusy} onClick={() => runAction('cancel')}>Cancel booking</button></>}{currentStatus === 'approved' && <><button type="button" className="booking-primary" disabled={actionBusy || (geofenceEnabled && !geofenceReady)} onClick={() => runAction('pickup')}>Record pickup</button>{geofenceEnabled && !geofenceReady && <p className="booking-geofence-pickup-note">Set a booking geofence before recording pickup.</p>}<label>Cancellation reason (optional)<input value={cancelReason} onChange={event => setCancelReason(event.target.value)} /></label><button type="button" className="booking-secondary" disabled={actionBusy} onClick={() => runAction('cancel')}>Cancel booking</button></>}{currentStatus === 'active' && <button type="button" className="booking-primary" disabled={actionBusy} onClick={() => runAction('return')}>Record return</button>}</div>}{actionError && <p role="alert" className="booking-error">{actionError}</p>}
      </section></div>}
  </main>;
}
