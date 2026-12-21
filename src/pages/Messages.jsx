import React, { useMemo, useState } from 'react';
import PageHeader from '../components/PageHeader';
import { addDemoMessage, createSeedConversations, markConversationRead, searchConversations } from '../services/messagesDemo';
import './Messages.css';

function formatTime(value) {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? 'Time unavailable' : new Intl.DateTimeFormat('en-PH', { hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Manila' }).format(date);
}

export default function Messages() {
  const [conversations, setConversations] = useState(createSeedConversations);
  const [query, setQuery] = useState('');
  const [selectedId, setSelectedId] = useState(null);
  const [draft, setDraft] = useState('');
  const [savedNotice, setSavedNotice] = useState(false);
  const filtered = useMemo(() => searchConversations(conversations, query), [conversations, query]);
  const selected = conversations.find(item => item.id === selectedId) || null;

  function selectConversation(id) {
    setSelectedId(id);
    setConversations(current => markConversationRead(current, id));
    setSavedNotice(false);
  }

  function sendMessage(event) {
    event.preventDefault();
    if (!selected || !draft.trim()) return;
    setConversations(current => addDemoMessage(current, selected.id, draft));
    setDraft('');
    setSavedNotice(true);
  }

  return <div className="messages-page">
    <PageHeader title="Messages" description="Review customer conversations in a local-only staff preview." />
    <div className="messages-preview-label" role="note"><span className="messages-demo-pill">Demo / Preview</span> Fictional conversations only. Nothing here is sent to customers.</div>
    <section className={'messages-workspace' + (selected ? ' messages-workspace--selected' : '')} aria-label="Demo messages inbox">
      <aside className="messages-inbox" aria-label="Conversations">
        <div className="messages-inbox-heading"><h2>Conversations</h2><span>{conversations.length}</span></div>
        <label className="messages-search-label" htmlFor="messages-search">Search conversations</label>
        <input id="messages-search" className="messages-search" type="search" role="searchbox" aria-label="Search conversations" placeholder="Customer or message" value={query} onChange={event => setQuery(event.target.value)} />
        <div className="messages-conversation-list">
          {filtered.length ? filtered.map(conversation => <button key={conversation.id} type="button" className={'messages-conversation' + (selectedId === conversation.id ? ' messages-conversation--active' : '')} onClick={() => selectConversation(conversation.id)} aria-label={`${conversation.customerName}${conversation.unreadCount ? `, ${conversation.unreadCount} unread` : ''}`} aria-current={selectedId === conversation.id ? 'true' : undefined}>
            <span className="messages-avatar" aria-hidden="true">{conversation.customerInitials}</span>
            <span className="messages-conversation-copy"><span className="messages-conversation-title"><strong>{conversation.customerName}</strong><time dateTime={conversation.updatedAt}>{formatTime(conversation.updatedAt)}</time></span><span className="messages-preview-text">{conversation.lastMessagePreview}</span></span>
            {conversation.unreadCount > 0 && <span className="messages-unread" aria-label={`${conversation.unreadCount} unread`}>{conversation.unreadCount}</span>}
          </button>) : <p className="messages-empty-list">No conversations match your search.</p>}
        </div>
      </aside>
      <section className="messages-thread" aria-label="Selected conversation">
        {selected ? <>
          <header className="messages-thread-heading">
            <button className="messages-back" type="button" aria-label="Back to conversations" onClick={() => { setSelectedId(null); setSavedNotice(false); }}>‹ <span>Conversations</span></button>
            <div><h2>{selected.customerName}</h2><p>{selected.bookingLabel ? `${selected.bookingLabel} · ${selected.vehicleLabel}` : 'No booking linked'}</p></div>
            <span className="messages-demo-tag">DEMO</span>
          </header>
          <div className="messages-thread-body" aria-live="polite">
            {selected.messages.map(message => <article key={message.id} className={`messages-bubble messages-bubble--${message.sender}`}>
              <p>{message.text}</p><footer><time dateTime={message.timestamp}>{formatTime(message.timestamp)}</time><span>{message.sender === 'staff' ? 'Preview only · Not delivered' : message.read ? 'Read by staff' : 'Unread'}</span></footer>
            </article>)}
          </div>
          <form className="messages-composer" onSubmit={sendMessage}>
            <label htmlFor="messages-composer">Write a demo reply</label>
            <div className="messages-composer-row"><textarea id="messages-composer" aria-label="Write a demo reply" placeholder="Type a fictional preview reply…" rows="2" maxLength="1000" value={draft} onChange={event => { setDraft(event.target.value); setSavedNotice(false); }} /><button type="submit" disabled={!draft.trim()}>Send preview message</button></div>
            <div className="messages-composer-footer"><span>{savedNotice ? 'Saved in this preview. Nothing was sent.' : 'Replies stay local to this Messages preview.'}</span><span>{draft.length}/1000</span></div>
          </form>
        </> : <div className="messages-thread-empty"><span aria-hidden="true">✉</span><h2>Choose a conversation</h2><p>Choose a conversation to view the preview.</p></div>}
      </section>
    </section>
  </div>;
}
