// Pizzu Voice Chat control room: owner and officials. Plain JS, no build step.
(() => {
  const $ = (s, el = document) => el.querySelector(s);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const fmt = (n) => Number(n || 0).toLocaleString('en-US');
  const usd = (n) => '$' + Number(n || 0).toFixed(2);
  const colors = ['#F2B544', '#27C2B0', '#E5487D', '#9B6BFF', '#6FB6FF', '#8FE39B', '#FF9D5C', '#F7A8C4'];
  const av = (u) => `<span class="av" style="background:${colors[(u.sid || 0) % colors.length]}">${esc((u.name || '?').slice(0, 1).toUpperCase())}</span>`;
  const roleName = { owner: 'Owner', official: 'Official', superadmin: 'Super Admin', manager: 'Manager', bd: 'BD', agency: 'Agency', host: 'Host', user: 'User' };

  let token = localStorage.getItem('panelToken');
  let me = null;
  let chatTimer = null;

  function toast(msg) {
    const t = $('#toast');
    t.textContent = msg;
    t.classList.add('on');
    clearTimeout(toast.h);
    toast.h = setTimeout(() => t.classList.remove('on'), 2600);
  }

  async function api(path, opts = {}) {
    const res = await fetch(path.startsWith('/') ? path : `/panel/api/${path}`, {
      method: opts.method || 'GET',
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: opts.body ? JSON.stringify(opts.body) : undefined,
    });
    const data = await res.json().catch(() => ({}));
    if (res.status === 401 && token) { logout(); throw new Error('Please log in again'); }
    if (!res.ok) throw new Error(data.error || 'Something went wrong');
    return data;
  }

  function logout() {
    token = null;
    localStorage.removeItem('panelToken');
    clearInterval(chatTimer);
    $('#app').classList.add('hidden');
    $('#login').classList.remove('hidden');
  }

  // ---------- routing
  const pages = {
    dashboard: { label: 'Dashboard', render: dashboard },
    officials: { label: 'Officials', owner: true, render: officials },
    superadmins: { label: 'Super Admins', render: superAdmins },
    chat: { label: 'Chat', render: chat },
    salary: { label: 'Salary', owner: true, render: salary },
    users: { label: 'App users', owner: true, render: users },
    offers: { label: 'Home offers', render: offers },
    broadcast: { label: 'Broadcast & lucky', owner: true, render: broadcastPage },
    settings: { label: 'Password', render: settings },
  };

  function nav(unread = 0) {
    const cur = (location.hash || '#dashboard').slice(1).split('/')[0];
    $('#nav').innerHTML = Object.entries(pages)
      .filter(([, p]) => !p.owner || me.role === 'owner')
      .map(([k, p]) => `<a href="#${k}" class="${k === cur ? 'on' : ''}">${p.label}${k === 'chat' && unread ? `<span class="badge">${unread}</span>` : ''}</a>`)
      .join('');
  }

  async function route() {
    clearInterval(chatTimer);
    const [key, arg] = (location.hash || '#dashboard').slice(1).split('/');
    const page = pages[key] && (!pages[key].owner || me.role === 'owner') ? pages[key] : pages.dashboard;
    $('#title').textContent = page.label;
    $('.side').classList.remove('open');
    nav();
    const view = $('#view');
    view.innerHTML = '<p class="muted">Loading…</p>';
    try {
      await page.render(view, arg);
    } catch (e) {
      view.innerHTML = `<div class="card"><p class="err">${esc(e.message)}</p></div>`;
    }
  }

  // ---------- pages
  async function dashboard(view) {
    const d = await api('dashboard');
    const r = d.roles;
    const chain = me.role === 'owner'
      ? ['Owner', 'Official', 'Super Admin', 'Manager', 'BD', 'Agency', 'Host']
      : ['You (Official)', 'Super Admin', 'Manager', 'BD', 'Agency', 'Host'];
    view.innerHTML = `
      <div class="hero">
        <h1>Hello, ${esc(me.name)}</h1>
        <p class="muted">${me.role === 'owner' ? 'Run the whole app from here.' : 'Run your Super Admin team from here.'}</p>
        <div class="chain">${chain.map((c, i) => `${i ? '<i>›</i>' : ''}<span>${c}</span>`).join('')}</div>
      </div>
      <div class="grid">
        ${me.role === 'owner' ? stat('Officials', r.official) : ''}
        ${stat(me.role === 'owner' ? 'Super Admins' : 'My Super Admins', d.mySuperAdmins)}
        ${stat('Managers', r.manager)}
        ${stat('BDs', r.bd)}
        ${stat('Agencies', r.agency)}
        ${stat('Hosts', r.host)}
        ${stat('Users', r.user)}
        ${stat('Rooms', d.rooms)}
      </div>
      <h3 style="margin-top:22px">Last 24 hours</h3>
      <div class="grid">
        ${stat('New users', d.today.newUsers)}
        ${stat('Gifts (gold)', d.today.giftGold)}
        ${stat('Play Store purchases', d.today.storePurchases)}
        ${stat('Gold sold', d.today.purchasedGold)}
      </div>`;
  }
  const stat = (lbl, n) => `<div class="card stat"><div class="num">${fmt(n)}</div><div class="lbl">${lbl}</div></div>`;

  async function officials(view) {
    const d = await api('officials');
    view.innerHTML = `
      <div class="card stack">
        <h3>Add an Official</h3>
        <form id="offForm" class="form">
          <label>Name<input name="name" required minlength="2"></label>
          <label>Login<input name="login" required minlength="3"></label>
          <label>Password<input name="password" type="password" required minlength="6"></label>
          <button class="btn gold">Create</button>
        </form>
      </div>
      <div class="card" style="margin-top:14px">
        <div class="table-wrap"><table>
          <thead><tr><th>Official</th><th>Login</th><th>Super Admins</th><th>Status</th><th></th></tr></thead>
          <tbody>${d.officials.map((o) => `
            <tr>
              <td>${av(o)}${esc(o.name)} <span class="muted small">SID ${o.sid}</span></td>
              <td>${esc(o.login)}</td>
              <td>${o.superAdmins}</td>
              <td><span class="pill ${o.banned ? 'no' : 'ok'}">${o.banned ? 'Banned' : 'Active'}</span></td>
              <td class="row">
                <button class="link" data-reset="${o.sid}">Reset password</button>
                <button class="link" data-ban="${o.sid}" data-on="${o.banned ? 0 : 1}">${o.banned ? 'Unban' : 'Ban'}</button>
              </td>
            </tr>`).join('') || '<tr><td colspan="5" class="muted">No Officials yet</td></tr>'}
          </tbody></table></div>
      </div>`;
    $('#offForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      try { await api('officials', { method: 'POST', body: f }); toast('Official added'); route(); } catch (err) { toast(err.message); }
    });
    view.querySelectorAll('[data-ban]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`officials/${b.dataset.ban}`, { method: 'PATCH', body: { banned: b.dataset.on === '1' } }); route(); } catch (err) { toast(err.message); }
    }));
    view.querySelectorAll('[data-reset]').forEach((b) => b.addEventListener('click', async () => {
      const password = prompt('New password (at least 6 characters)');
      if (!password) return;
      try { await api(`officials/${b.dataset.reset}`, { method: 'PATCH', body: { password } }); toast('Password changed'); } catch (err) { toast(err.message); }
    }));
  }

  async function superAdmins(view, sid) {
    if (sid) return superAdminBill(view, sid);
    const [d, offs] = await Promise.all([api('superadmins'), me.role === 'owner' ? api('officials') : Promise.resolve(null)]);
    view.innerHTML = `
      <div class="card stack">
        <h3>Add to the Super Admin team</h3>
        <p class="muted small">The user first creates an account in the app. Then enter their SID here.</p>
        <form id="saForm" class="form">
          <label>User SID<input name="sid" inputmode="numeric" required></label>
          ${offs ? `<label>Under which Official<select name="officialSid" required>${offs.officials.map((o) => `<option value="${o.sid}">${esc(o.name)}</option>`).join('')}</select></label>` : ''}
          <button class="btn gold">Add</button>
        </form>
      </div>
      <div class="card" style="margin-top:14px">
        <div class="table-wrap"><table>
          <thead><tr><th>Super Admin</th>${me.role === 'owner' ? '<th>Official</th>' : ''}<th>Managers</th><th>BDs</th><th></th></tr></thead>
          <tbody>${d.superAdmins.map((s) => `
            <tr>
              <td>${av(s)}${esc(s.name)} <span class="muted small">SID ${s.sid}</span></td>
              ${me.role === 'owner' ? `<td>${esc(s.official?.name || '—')}</td>` : ''}
              <td>${s.managers}</td><td>${s.bds}</td>
              <td class="row">
                <a class="link" href="#superadmins/${s.sid}">Salary bill</a>
                <a class="link" href="#chat/${s.sid}">Chat${s.unread ? ` <span class="badge">${s.unread}</span>` : ''}</a>
                <button class="link" data-rm="${s.sid}">Remove</button>
              </td>
            </tr>`).join('') || `<tr><td colspan="5" class="muted">The team is empty</td></tr>`}
          </tbody></table></div>
      </div>`;
    $('#saForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      const body = { sid: Number(f.sid) };
      if (f.officialSid) body.officialSid = Number(f.officialSid);
      try { await api('superadmins', { method: 'POST', body }); toast('Super Admin added'); route(); } catch (err) { toast(err.message); }
    });
    view.querySelectorAll('[data-rm]').forEach((b) => b.addEventListener('click', async () => {
      if (!confirm('Remove this Super Admin from the team? Their role becomes user.')) return;
      try { await api(`superadmins/${b.dataset.rm}`, { method: 'DELETE' }); route(); } catch (err) { toast(err.message); }
    }));
  }

  async function superAdminBill(view, sid) {
    const d = await api(`superadmins/${sid}/bill`);
    const p = d.pay;
    $('#title').textContent = `${d.superAdmin.name} · salary bill`;
    view.innerHTML = `
      <p><a class="link" href="#superadmins">‹ Back</a></p>
      <div class="hero"><div class="muted">Month ${esc(d.month)}</div><div class="num" style="font-size:44px;color:var(--zari)">${usd(p.total)}</div><div>Level ${p.level}</div></div>
      <div class="grid">
        ${stat('Agency income ($)', p.income)}${stat('Fixed salary ($)', p.fixedSalary)}${stat('Commission ($)', p.commission)}${stat('Recruit gold', p.recruit.coins)}
      </div>
      <div class="card" style="margin-top:14px"><div class="table-wrap"><table>
        <thead><tr><th>Agency</th><th>BD</th><th>Income</th></tr></thead>
        <tbody>${d.agencies.concat(d.direct.map((x) => ({ ...x, bd: { name: 'Direct' } }))).map((a) => `<tr><td>${av(a.agency)}${esc(a.agency.name)}</td><td>${esc(a.bd?.name)}</td><td>${usd(a.usd)}</td></tr>`).join('') || '<tr><td colspan="3" class="muted">No income this month</td></tr>'}</tbody>
      </table></div></div>`;
  }

  async function chat(view, sid) {
    const peers = me.role === 'owner'
      ? [...(await api('officials')).officials.map((o) => ({ ...o, tag: 'Official' })), ...(await api('superadmins')).superAdmins.map((s) => ({ ...s, tag: 'Super Admin' }))]
      : (await api('superadmins')).superAdmins.map((s) => ({ ...s, tag: 'Super Admin' }));
    if (!sid && peers.length) sid = String(peers[0].sid);
    view.innerHTML = `
      <div class="chat">
        <div class="card peers">${peers.map((p) => `
          <button class="peer ${String(p.sid) === sid ? 'on' : ''}" data-sid="${p.sid}">
            <span>${av(p)}${esc(p.name)}<br><span class="muted small">${p.tag}</span></span>
            ${p.unread ? `<span class="badge">${p.unread}</span>` : ''}
          </button>`).join('') || '<p class="muted">Build your Super Admin team first</p>'}
        </div>
        <div class="thread">
          <div class="msgs" id="msgs"></div>
          <form class="composer" id="composer">
            <input name="body" placeholder="Write a message" autocomplete="off" ${sid ? '' : 'disabled'}>
            <button class="btn gold" ${sid ? '' : 'disabled'}>Send</button>
          </form>
        </div>
      </div>
      <p class="muted small">${me.role === 'official' ? 'An Official chats only with their own Super Admins. Super Admins reply from Messages in the app.' : ''}</p>`;
    view.querySelectorAll('.peer').forEach((b) => b.addEventListener('click', () => { location.hash = `#chat/${b.dataset.sid}`; }));
    if (!sid) return;
    const box = $('#msgs');
    let last = '';
    const load = async () => {
      const d = await api(`chats/${sid}`);
      const html = d.messages.map((m) => `<div class="msg ${m.type === 'system' ? 'system' : m.mine ? 'mine' : ''}">${esc(m.body)}<time>${new Date(m.at).toLocaleString()}</time></div>`).join('') || '<p class="muted">No messages yet. Say hello to start.</p>';
      if (html !== last) { last = html; box.innerHTML = html; box.scrollTop = box.scrollHeight; }
    };
    await load();
    chatTimer = setInterval(() => load().catch(() => {}), 4000);
    $('#composer').addEventListener('submit', async (e) => {
      e.preventDefault();
      const input = e.target.body;
      const body = input.value.trim();
      if (!body) return;
      input.value = '';
      try { await api(`chats/${sid}`, { method: 'POST', body: { body } }); await load(); } catch (err) { toast(err.message); input.value = body; }
    });
  }

  async function salary(view) {
    const d = await api('/earnings/settlements/all');
    const kinds = { host: 'Host', agency: 'Agency', bd: 'BD', superadmin: 'Super Admin', recruit: 'Recruit reward' };
    view.innerHTML = `
      <div class="card stack">
        <h3>Close a week or month</h3>
        <p class="muted small">Closing creates a salary slip for every host, agency, BD and Super Admin. Running it again does not create duplicates.</p>
        <div class="row">
          <button class="btn gold" data-settle="week">Close last week</button>
          <button class="btn" data-settle="month">Close last month</button>
        </div>
      </div>
      <div class="card" style="margin-top:14px"><div class="table-wrap"><table>
        <thead><tr><th>Who</th><th>Type</th><th>Period</th><th>Amount</th><th>Status</th><th></th></tr></thead>
        <tbody>${d.settlements.map((s) => `
          <tr>
            <td>${av(s)}${esc(s.name)} <span class="muted small">SID ${s.sid}</span></td>
            <td>${kinds[s.kind] || esc(s.kind)}</td>
            <td>${s.period_type === 'week' ? 'Week' : 'Month'} ${esc(s.period_key)}</td>
            <td>${[s.usd > 0 ? usd(s.usd) : '', s.coins > 0 ? fmt(s.coins) + ' gold' : '', s.beans > 0 ? fmt(s.beans) + ' beans' : ''].filter(Boolean).join(' + ') || '—'}</td>
            <td><span class="pill ${s.status === 'paid' ? 'ok' : ''}">${s.status === 'paid' ? 'Paid' : 'Pending'}</span></td>
            <td>${s.status === 'paid' ? '' : `<button class="link" data-paid="${s.id}">Mark paid</button>`}</td>
          </tr>`).join('') || '<tr><td colspan="6" class="muted">No slips yet</td></tr>'}
        </tbody></table></div></div>`;
    view.querySelectorAll('[data-settle]').forEach((b) => b.addEventListener('click', async () => {
      b.disabled = true;
      try { const r = await api('/earnings/settle', { method: 'POST', body: { type: b.dataset.settle, period: 'last' } }); toast(`${r.created} new slips created`); route(); } catch (err) { toast(err.message); b.disabled = false; }
    }));
    view.querySelectorAll('[data-paid]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`/earnings/settlements/${b.dataset.paid}/paid`, { method: 'POST' }); route(); } catch (err) { toast(err.message); }
    }));
  }

  async function users(view) {
    view.innerHTML = `
      <form id="userSearch" class="row card"><input name="q" placeholder="Name, SID or special ID" style="flex:1"><button class="btn gold">Search</button></form>
      <p class="muted small" style="margin:10px 4px">Tap a user to send coins, give SVIP, a job role (Host, Agency, BD...), a special ID, or to ban.</p>
      <div id="userRows" class="user-list"></div>`;
    let rows = [];
    let lastQ = '';
    const load = async (q = lastQ) => {
      lastQ = q;
      const d = await api(`users?q=${encodeURIComponent(q)}`);
      rows = d.users;
      $('#userRows').innerHTML = rows.map((u) => `
        <div class="user-card ${u.role === 'owner' ? '' : 'tap'}" ${u.role === 'owner' ? '' : `data-manage="${u.sid}" role="button" tabindex="0"`}>
          <div class="uc-main">
            ${av(u)}
            <div>
              <div class="uc-name">${esc(u.name)}</div>
              <div class="muted small">SID ${u.sid}${u.prettyId ? ` · ★ ${u.prettyId}` : ''}</div>
            </div>
          </div>
          <div class="uc-tags">
            <span class="pill">${roleName[u.role] || esc(u.role)}</span>
            <span class="pill">${fmt(u.coins)} gold</span>
            ${u.svipLevel ? `<span class="pill ok">SVIP${u.svipLevel}</span>` : ''}
            ${u.resellerType ? `<span class="pill ok">${esc(u.resellerType)} reseller</span>` : ''}
            <span class="pill ${u.banned ? 'no' : 'ok'}">${u.banned ? 'Banned' : 'Active'}</span>
          </div>
          ${u.role === 'owner' ? '' : '<span class="btn gold small uc-btn">Manage</span>'}
        </div>`).join('') || '<div class="card muted">No users found</div>';
      view.querySelectorAll('[data-manage]').forEach((b) => {
        const open = () => manageUser(rows.find((u) => String(u.sid) === b.dataset.manage), () => load());
        b.addEventListener('click', open);
        b.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); open(); } });
      });
    };
    $('#userSearch').addEventListener('submit', (e) => { e.preventDefault(); load(e.target.q.value.trim()); });
    await load('');
  }

  /** Pop-up with everything the owner can do to one user. */
  function manageUser(u, done) {
    const box = document.createElement('div');
    box.className = 'modal';
    const levels = [0, 1, 2, 3, 4, 5, 6, 7, 8].map((l) => `<option value="${l}" ${l === u.svipLevel ? 'selected' : ''}>${l ? 'SVIP' + l : 'No SVIP'}</option>`).join('');
    box.innerHTML = `
      <div class="modal-card stack">
        <div class="row" style="justify-content:space-between"><h3>${av(u)}${esc(u.name)} <span class="muted small">SID ${u.sid}</span></h3><button class="link" data-close>Close</button></div>
        <p class="muted small">${roleName[u.role] || esc(u.role)} · ${fmt(u.coins)} gold · ${u.svipLevel ? 'SVIP' + u.svipLevel + (u.svipUntil ? ' until ' + esc(u.svipUntil.slice(0, 10)) : '') : 'no SVIP'} · ${u.resellerType ? esc(u.resellerType) + ' reseller' : 'not a reseller'}</p>
        <form data-f="coins" class="form">
          <label>Coins (use minus to take away)<input name="amount" type="number" required placeholder="50000"></label>
          <label>Note (optional)<input name="note" maxlength="120" placeholder="Event prize"></label>
          <button class="btn gold">Send coins</button>
        </form>
        <form data-f="role" class="form">
          <label>Job role<select name="role">
            ${['user', 'host', 'agency', 'bd', 'manager', 'superadmin'].map((r) => `<option value="${r}" ${u.role === r ? 'selected' : ''}>${r === 'user' ? 'No role (normal user)' : roleName[r]}</option>`).join('')}
          </select></label>
          <label><span data-under-label>Under (SID, optional)</span><input name="parentSid" type="number" min="1" placeholder="SID of their Agency / BD / Super Admin"></label>
          <p class="muted small" data-under-hint></p>
          <button class="btn gold">Save role</button>
        </form>
        <form data-f="pretty" class="form">
          <label>Special ID number${u.prettyId ? ` (now ★ ${u.prettyId})` : ''}<input name="prettyId" type="number" min="1" placeholder="888888" value="${u.prettyId || ''}"></label>
          <label>Style<select name="style"><option value="gold">Gold</option><option value="diamond" ${u.prettyStyle === 'diamond' ? 'selected' : ''}>Diamond</option><option value="royal" ${u.prettyStyle === 'royal' ? 'selected' : ''}>Royal</option></select></label>
          <label>Days (0 = forever)<input name="days" type="number" min="0" max="3650" value="0"></label>
          <button class="btn gold">Give special ID</button>
          ${u.prettyId ? '<button type="button" class="link" data-unpretty>Remove special ID</button>' : ''}
        </form>
        <form data-f="svip" class="form">
          <label>SVIP level<select name="level">${levels}</select></label>
          <label>Days<input name="days" type="number" min="1" max="3650" value="30"></label>
          <button class="btn gold">Set SVIP</button>
        </form>
        <form data-f="reseller" class="form">
          <label>Reseller<select name="type"><option value="none">Not a reseller</option><option value="private" ${u.resellerType === 'private' ? 'selected' : ''}>Private reseller</option><option value="public" ${u.resellerType === 'public' ? 'selected' : ''}>Public reseller</option></select></label>
          <label>Bond ($)<input name="bondUsd" type="number" min="0" value="0"></label>
          <button class="btn gold">Save reseller</button>
        </form>
        <div class="row" style="justify-content:space-between">
          <span class="muted small">A ban logs the user out at once and blocks the app.</span>
          <button class="btn ${u.banned ? 'gold' : 'danger'}" data-ban>${u.banned ? 'Unban ID' : 'Ban ID'}</button>
        </div>
      </div>`;
    document.body.appendChild(box);
    const close = () => { box.remove(); done(); };
    box.addEventListener('click', (e) => { if (e.target === box) close(); });
    box.querySelector('[data-close]').addEventListener('click', close);
    const send = async (path, body, msg) => {
      try {
        const r = await api(`users/${u.sid}/${path}`, { method: 'POST', body });
        if (r.user) Object.assign(u, r.user);
        toast(msg);
        close();
      } catch (err) { toast(err.message); }
    };
    box.querySelectorAll('form').forEach((f) => f.addEventListener('submit', (e) => {
      e.preventDefault();
      const v = Object.fromEntries(new FormData(f));
      if (f.dataset.f === 'coins') {
        const amount = Number(v.amount);
        if (!amount) return toast('Enter an amount');
        if (amount < 0 && !confirm(`Take ${fmt(-amount)} coins from ${u.name}?`)) return;
        send('coins', { amount, note: v.note || undefined }, amount > 0 ? `${fmt(amount)} coins sent` : `${fmt(-amount)} coins taken`);
      } else if (f.dataset.f === 'role') {
        const parentSid = Number(v.parentSid || 0) || null;
        send('role', { role: v.role, parentSid }, v.role === 'user' ? 'Role removed' : `${roleName[v.role]} saved`);
      } else if (f.dataset.f === 'pretty') {
        const n = Number(v.prettyId);
        if (!n) return toast('Enter the ID number');
        send('pretty', { prettyId: n, style: v.style, days: Number(v.days || 0) }, `Special ID ${n} given`);
      } else if (f.dataset.f === 'svip') {
        send('svip', { level: Number(v.level), days: Number(v.days || 30) }, Number(v.level) ? `SVIP${v.level} set` : 'SVIP removed');
      } else {
        send('reseller', { type: v.type, bondUsd: Number(v.bondUsd || 0) }, v.type === 'none' ? 'Reseller removed' : 'Reseller saved');
      }
    }));
    // explain who each role goes under
    const under = { user: '', host: 'Host goes under an Agency: enter the Agency SID.', agency: 'Agency goes under a BD or a Super Admin: enter their SID.', bd: 'BD goes under a Manager or a Super Admin: enter their SID.', manager: 'Manager goes under a Super Admin: enter their SID.', superadmin: 'Super Admin goes under an Official: enter the Official SID, or leave it empty to keep them under you.' };
    const roleSel = box.querySelector('form[data-f=role] [name=role]');
    const showHint = () => {
      box.querySelector('[data-under-hint]').textContent = under[roleSel.value] || '';
      box.querySelector('form[data-f=role] [name=parentSid]').closest('label').style.display = roleSel.value === 'user' ? 'none' : '';
    };
    roleSel.addEventListener('change', showHint);
    showHint();
    const un = box.querySelector('[data-unpretty]');
    if (un) un.addEventListener('click', () => send('pretty', { prettyId: null }, 'Special ID removed'));
    box.querySelector('[data-ban]').addEventListener('click', () => {
      if (!u.banned && !confirm(`Ban ${u.name} (SID ${u.sid})? They are logged out at once.`)) return;
      send('ban', { banned: !u.banned }, u.banned ? 'ID unbanned' : 'ID banned');
    });
  }

  async function broadcastPage(view) {
    const { settings: st } = await api('settings');
    view.innerHTML = `
      <div class="card stack">
        <h3>Announcement bar</h3>
        <p class="muted small">Shows at once to everyone who has the app open.</p>
        <form id="bcForm" class="row"><input name="text" required minlength="2" maxlength="160" placeholder="Big event tonight at 9 in room 123456" style="flex:1"><button class="btn gold">Send to everyone</button></form>
      </div>
      <div class="card stack" style="margin-top:14px">
        <h3>Automatic announcements and lucky gifts</h3>
        <form id="stForm" class="form">
          <label>Lucky gifts<select name="luckyGifts"><option value="true" ${st.luckyGifts ? 'selected' : ''}>On</option><option value="false" ${st.luckyGifts ? '' : 'selected'}>Off</option></select></label>
          <label>Announce gifts worth (coins) or more<input name="giftBroadcastMin" type="number" min="1" value="${st.giftBroadcastMin}"></label>
          <label>Announce lucky bags of (coins) or more<input name="bagBroadcastMin" type="number" min="1" value="${st.bagBroadcastMin}"></label>
          <label>Announce lucky wins of (x price) or more<input name="luckyBroadcastX" type="number" min="1" value="${st.luckyBroadcastX}"></label>
          <button class="btn gold">Save</button>
        </form>
        <p class="muted small">Lucky gifts pay out at random, which app stores and some countries treat as gambling. Check the rules where you publish before turning them on.</p>
      </div>`;
    $('#bcForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try { await api('broadcast', { method: 'POST', body: { text: e.target.text.value.trim() } }); toast('Sent to everyone online'); e.target.reset(); } catch (err) { toast(err.message); }
    });
    $('#stForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      const v = Object.fromEntries(new FormData(e.target));
      const body = { luckyGifts: v.luckyGifts === 'true', giftBroadcastMin: Number(v.giftBroadcastMin), bagBroadcastMin: Number(v.bagBroadcastMin), luckyBroadcastX: Number(v.luckyBroadcastX) };
      try { await api('settings', { method: 'PATCH', body }); toast('Saved'); } catch (err) { toast(err.message); }
    });
  }

  /** Reads a picked picture file as a data URL. */
  const readFile = (file) => new Promise((res, rej) => { const r = new FileReader(); r.onload = () => res(r.result); r.onerror = rej; r.readAsDataURL(file); });
  const uploadBanner = async (file) => {
    if (file.size > 2.5 * 1024 * 1024) throw new Error('The banner must be under 2.5 MB');
    const { url } = await api('banners', { method: 'POST', body: { image: await readFile(file) } });
    return url;
  };

  async function offers(view) {
    const d = await api('/offers/all');
    const card = (o) => {
      if (o.image && (o.image.startsWith('/') || o.image.startsWith('http'))) return `<img class="banner-prev" src="${esc(o.image)}" alt="">`;
      const [a, b] = String(o.colors || '#6D3FE0,#E5487D').split(',');
      return `<div class="offer" style="background:linear-gradient(135deg,${esc(a)},${esc(b)})"><div><b>${esc(o.title)}</b>${esc(o.subtitle)}</div>${o.badge ? `<div class="bdg">${esc(o.badge)}</div>` : ''}</div>`;
    };
    view.innerHTML = `
      <div class="card stack">
        <h3>New offer (home slider)</h3>
        <form id="offerForm" class="form">
          <label>Title<input name="title" required maxlength="60"></label>
          <label>Subtitle<input name="subtitle" maxlength="90"></label>
          <label>Badge<input name="badge" maxlength="12" placeholder="-40%"></label>
          <label>Banner picture (1080 × 420)<input name="file" type="file" accept="image/png,image/jpeg,image/webp,image/gif"></label>
          <label>Color 1<input name="c1" type="color" value="#6D3FE0"></label>
          <label>Color 2<input name="c2" type="color" value="#E5487D"></label>
          <label>What opens on tap<select name="action">
            <option value="recharge">Recharge</option><option value="bundle">Bundle</option><option value="store">Store</option><option value="svip">SVIP</option><option value="family">Family</option><option value="tasks">Daily rewards</option><option value="none">Nothing</option>
          </select></label>
          <label>Target<input name="target" placeholder="bundle_royal_week / frame / ride"></label>
          <label>Order<input name="sort" type="number" value="10"></label>
          <button class="btn gold">Add</button>
        </form>
      </div>
      <div class="stack" style="margin-top:14px">${d.offers.map((o) => `
        <div class="card row" style="justify-content:space-between">
          <div style="flex:1;min-width:240px">${card(o)}</div>
          <div class="row">
            <span class="pill ${o.active ? 'ok' : 'no'}">${o.active ? 'Running' : 'Off'}</span>
            <button class="link" data-toggle="${o.id}" data-on="${o.active ? 0 : 1}">${o.active ? 'Turn off' : 'Turn on'}</button>
            <label class="link">Change picture<input type="file" accept="image/png,image/jpeg,image/webp,image/gif" data-pic="${o.id}" hidden></label>
            <button class="link" data-del="${o.id}">Remove</button>
          </div>
        </div>`).join('')}
      </div>`;
    $('#offerForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      const body = { title: f.title, subtitle: f.subtitle, badge: f.badge, colors: `${f.c1.toUpperCase()},${f.c2.toUpperCase()}`, action: f.action, target: f.target, sort: Number(f.sort || 0) };
      try {
        if (f.file && f.file.size) body.image = await uploadBanner(f.file);
        await api('/offers', { method: 'POST', body }); toast('Offer added'); route();
      } catch (err) { toast(err.message); }
    });
    view.querySelectorAll('[data-toggle]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`/offers/${b.dataset.toggle}`, { method: 'PATCH', body: { active: b.dataset.on === '1' } }); route(); } catch (err) { toast(err.message); }
    }));
    view.querySelectorAll('[data-pic]').forEach((inp) => inp.addEventListener('change', async () => {
      const file = inp.files && inp.files[0];
      if (!file) return;
      try { const image = await uploadBanner(file); await api(`/offers/${inp.dataset.pic}`, { method: 'PATCH', body: { image } }); toast('Picture changed'); route(); } catch (err) { toast(err.message); }
    }));
    view.querySelectorAll('[data-del]').forEach((b) => b.addEventListener('click', async () => {
      if (!confirm('Delete this offer?')) return;
      try { await api(`/offers/${b.dataset.del}`, { method: 'DELETE' }); route(); } catch (err) { toast(err.message); }
    }));
  }

  async function settings(view) {
    view.innerHTML = `
      <div class="card stack" style="max-width:420px">
        <h3>Change password</h3>
        <form id="pwForm" class="stack">
          <label>Old password<input name="old" type="password" required></label>
          <label>New password<input name="password" type="password" minlength="6" required></label>
          <button class="btn gold">Change</button>
        </form>
      </div>`;
    $('#pwForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try { await api('password', { method: 'POST', body: Object.fromEntries(new FormData(e.target)) }); toast('Password changed'); e.target.reset(); } catch (err) { toast(err.message); }
    });
  }

  // ---------- boot
  async function start() {
    try {
      const d = await api('me');
      me = d.user;
    } catch {
      return logout();
    }
    $('#login').classList.add('hidden');
    $('#app').classList.remove('hidden');
    $('#meName').textContent = me.name;
    $('#meRole').textContent = `${roleName[me.role]} · SID ${me.sid}`;
    route();
  }

  $('#loginForm').addEventListener('submit', async (e) => {
    e.preventDefault();
    $('#loginErr').textContent = '';
    try {
      const d = await api('login', { method: 'POST', body: Object.fromEntries(new FormData(e.target)) });
      token = d.token;
      localStorage.setItem('panelToken', token);
      start();
    } catch (err) {
      $('#loginErr').textContent = err.message;
    }
  });
  $('#logout').addEventListener('click', logout);
  $('#menuBtn').addEventListener('click', () => $('.side').classList.toggle('open'));
  window.addEventListener('hashchange', () => me && route());
  if (token) start(); else logout();
})();
