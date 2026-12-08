enum CustomerDataSource { localPrototype, developmentDemo, backend }

CustomerDataSource customerDataSource({
  required bool backendIdentity,
  bool demo = false,
}) => backendIdentity
    ? CustomerDataSource.backend
    : demo
    ? CustomerDataSource.developmentDemo
    : CustomerDataSource.localPrototype;

const backendBookingUnavailable =
    'Bookings and payment receipts are not connected for this account.';
