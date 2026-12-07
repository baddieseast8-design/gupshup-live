// Gupshup Live control room: owner and officials. Plain JS, no build step.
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
    if (res.status === 401 && token) { logout(); throw new Error('Dobara login karein'); }
    if (!res.ok) throw new Error(data.error || 'Kuch ghalat ho gaya');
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
    chat: { label: 'Baat cheet', render: chat },
    salary: { label: 'Salary', owner: true, render: salary },
    users: { label: 'App users', owner: true, render: users },
    offers: { label: 'Home offers', render: offers },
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
    view.innerHTML = '<p class="muted">Load ho raha hai…</p>';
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
      : ['Aap (Official)', 'Super Admin', 'Manager', 'BD', 'Agency', 'Host'];
    view.innerHTML = `
      <div class="hero">
        <h1>Salam, ${esc(me.name)}</h1>
        <p class="muted">${me.role === 'owner' ? 'Poori app ka control yahan se.' : 'Apni Super Admin team yahan se chalayein.'}</p>
        <div class="chain">${chain.map((c, i) => `${i ? '<i>›</i>' : ''}<span>${c}</span>`).join('')}</div>
      </div>
      <div class="grid">
        ${me.role === 'owner' ? stat('Officials', r.official) : ''}
        ${stat(me.role === 'owner' ? 'Super Admins' : 'Meri Super Admins', d.mySuperAdmins)}
        ${stat('Managers', r.manager)}
        ${stat('BDs', r.bd)}
        ${stat('Agencies', r.agency)}
        ${stat('Hosts', r.host)}
        ${stat('Users', r.user)}
        ${stat('Rooms', d.rooms)}
      </div>
      <h3 style="margin-top:22px">Pichle 24 ghante</h3>
      <div class="grid">
        ${stat('Naye users', d.today.newUsers)}
        ${stat('Gifts (gold)', d.today.giftGold)}
        ${stat('Play Store kharidari', d.today.storePurchases)}
        ${stat('Bika hua gold', d.today.purchasedGold)}
      </div>`;
  }
  const stat = (lbl, n) => `<div class="card stat"><div class="num">${fmt(n)}</div><div class="lbl">${lbl}</div></div>`;

  async function officials(view) {
    const d = await api('officials');
    view.innerHTML = `
      <div class="card stack">
        <h3>Naya Official banayein</h3>
        <form id="offForm" class="form">
          <label>Naam<input name="name" required minlength="2"></label>
          <label>Login<input name="login" required minlength="3"></label>
          <label>Password<input name="password" type="password" required minlength="6"></label>
          <button class="btn gold">Banayein</button>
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
              <td><span class="pill ${o.banned ? 'no' : 'ok'}">${o.banned ? 'Band' : 'Active'}</span></td>
              <td class="row">
                <button class="link" data-reset="${o.sid}">Password badlein</button>
                <button class="link" data-ban="${o.sid}" data-on="${o.banned ? 0 : 1}">${o.banned ? 'Kholein' : 'Band karein'}</button>
              </td>
            </tr>`).join('') || '<tr><td colspan="5" class="muted">Abhi koi Official nahi</td></tr>'}
          </tbody></table></div>
      </div>`;
    $('#offForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      try { await api('officials', { method: 'POST', body: f }); toast('Official ban gaya'); route(); } catch (err) { toast(err.message); }
    });
    view.querySelectorAll('[data-ban]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`officials/${b.dataset.ban}`, { method: 'PATCH', body: { banned: b.dataset.on === '1' } }); route(); } catch (err) { toast(err.message); }
    }));
    view.querySelectorAll('[data-reset]').forEach((b) => b.addEventListener('click', async () => {
      const password = prompt('Naya password (kam az kam 6 harf)');
      if (!password) return;
      try { await api(`officials/${b.dataset.reset}`, { method: 'PATCH', body: { password } }); toast('Password badal gaya'); } catch (err) { toast(err.message); }
    }));
  }

  async function superAdmins(view, sid) {
    if (sid) return superAdminBill(view, sid);
    const [d, offs] = await Promise.all([api('superadmins'), me.role === 'owner' ? api('officials') : Promise.resolve(null)]);
    view.innerHTML = `
      <div class="card stack">
        <h3>Super Admin team mein shamil karein</h3>
        <p class="muted small">User pehle app mein account banaye. Phir us ki SID yahan likhein.</p>
        <form id="saForm" class="form">
          <label>User SID<input name="sid" inputmode="numeric" required></label>
          ${offs ? `<label>Kis Official ke neeche<select name="officialSid" required>${offs.officials.map((o) => `<option value="${o.sid}">${esc(o.name)}</option>`).join('')}</select></label>` : ''}
          <button class="btn gold">Shamil karein</button>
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
                <a class="link" href="#chat/${s.sid}">Baat karein${s.unread ? ` <span class="badge">${s.unread}</span>` : ''}</a>
                <button class="link" data-rm="${s.sid}">Hatayein</button>
              </td>
            </tr>`).join('') || `<tr><td colspan="5" class="muted">Abhi team khali hai</td></tr>`}
          </tbody></table></div>
      </div>`;
    $('#saForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      const body = { sid: Number(f.sid) };
      if (f.officialSid) body.officialSid = Number(f.officialSid);
      try { await api('superadmins', { method: 'POST', body }); toast('Super Admin shamil ho gaya'); route(); } catch (err) { toast(err.message); }
    });
    view.querySelectorAll('[data-rm]').forEach((b) => b.addEventListener('click', async () => {
      if (!confirm('Is Super Admin ko team se hatayein? Un ka role user ho jayega.')) return;
      try { await api(`superadmins/${b.dataset.rm}`, { method: 'DELETE' }); route(); } catch (err) { toast(err.message); }
    }));
  }

  async function superAdminBill(view, sid) {
    const d = await api(`superadmins/${sid}/bill`);
    const p = d.pay;
    $('#title').textContent = `${d.superAdmin.name} · salary bill`;
    view.innerHTML = `
      <p><a class="link" href="#superadmins">‹ Wapas</a></p>
      <div class="hero"><div class="muted">Mahina ${esc(d.month)}</div><div class="num" style="font-size:44px;color:var(--zari)">${usd(p.total)}</div><div>Level ${p.level}</div></div>
      <div class="grid">
        ${stat('Agencies ki income ($)', p.income)}${stat('Fixed salary ($)', p.fixedSalary)}${stat('Commission ($)', p.commission)}${stat('Recruit gold', p.recruit.coins)}
      </div>
      <div class="card" style="margin-top:14px"><div class="table-wrap"><table>
        <thead><tr><th>Agency</th><th>BD</th><th>Income</th></tr></thead>
        <tbody>${d.agencies.concat(d.direct.map((x) => ({ ...x, bd: { name: 'Seedhi' } }))).map((a) => `<tr><td>${av(a.agency)}${esc(a.agency.name)}</td><td>${esc(a.bd?.name)}</td><td>${usd(a.usd)}</td></tr>`).join('') || '<tr><td colspan="3" class="muted">Is mahine koi income nahi</td></tr>'}</tbody>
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
          </button>`).join('') || '<p class="muted">Pehle Super Admin team banayein</p>'}
        </div>
        <div class="thread">
          <div class="msgs" id="msgs"></div>
          <form class="composer" id="composer">
            <input name="body" placeholder="Message likhein" autocomplete="off" ${sid ? '' : 'disabled'}>
            <button class="btn gold" ${sid ? '' : 'disabled'}>Bhejein</button>
          </form>
        </div>
      </div>
      <p class="muted small">${me.role === 'official' ? 'Official sirf apne Super Admins se baat karta hai. Super Admin app ke Messages mein jawab dete hain.' : ''}</p>`;
    view.querySelectorAll('.peer').forEach((b) => b.addEventListener('click', () => { location.hash = `#chat/${b.dataset.sid}`; }));
    if (!sid) return;
    const box = $('#msgs');
    let last = '';
    const load = async () => {
      const d = await api(`chats/${sid}`);
      const html = d.messages.map((m) => `<div class="msg ${m.type === 'system' ? 'system' : m.mine ? 'mine' : ''}">${esc(m.body)}<time>${new Date(m.at).toLocaleString()}</time></div>`).join('') || '<p class="muted">Abhi koi message nahi. Salam se shuru karein.</p>';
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
        <h3>Hafta / mahina band karein</h3>
        <p class="muted small">Band karne se har host, agency, BD aur Super Admin ki salary slip ban jati hai. Dobara chalane se double nahi banti.</p>
        <div class="row">
          <button class="btn gold" data-settle="week">Pichla hafta band</button>
          <button class="btn" data-settle="month">Pichla mahina band</button>
        </div>
      </div>
      <div class="card" style="margin-top:14px"><div class="table-wrap"><table>
        <thead><tr><th>Kaun</th><th>Qisam</th><th>Muddat</th><th>Raqam</th><th>Status</th><th></th></tr></thead>
        <tbody>${d.settlements.map((s) => `
          <tr>
            <td>${av(s)}${esc(s.name)} <span class="muted small">SID ${s.sid}</span></td>
            <td>${kinds[s.kind] || esc(s.kind)}</td>
            <td>${s.period_type === 'week' ? 'Hafta' : 'Mahina'} ${esc(s.period_key)}</td>
            <td>${[s.usd > 0 ? usd(s.usd) : '', s.coins > 0 ? fmt(s.coins) + ' gold' : '', s.beans > 0 ? fmt(s.beans) + ' beans' : ''].filter(Boolean).join(' + ') || '—'}</td>
            <td><span class="pill ${s.status === 'paid' ? 'ok' : ''}">${s.status === 'paid' ? 'Ada' : 'Baqi'}</span></td>
            <td>${s.status === 'paid' ? '' : `<button class="link" data-paid="${s.id}">Ada ho gaya</button>`}</td>
          </tr>`).join('') || '<tr><td colspan="6" class="muted">Abhi koi slip nahi</td></tr>'}
        </tbody></table></div></div>`;
    view.querySelectorAll('[data-settle]').forEach((b) => b.addEventListener('click', async () => {
      b.disabled = true;
      try { const r = await api('/earnings/settle', { method: 'POST', body: { type: b.dataset.settle, period: 'last' } }); toast(`${r.created} nayi slips bani`); route(); } catch (err) { toast(err.message); b.disabled = false; }
    }));
    view.querySelectorAll('[data-paid]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`/earnings/settlements/${b.dataset.paid}/paid`, { method: 'POST' }); route(); } catch (err) { toast(err.message); }
    }));
  }

  async function users(view) {
    view.innerHTML = `
      <form id="userSearch" class="row card"><input name="q" placeholder="Naam ya SID" style="flex:1"><button class="btn gold">Dhoondein</button></form>
      <div class="card" style="margin-top:14px"><div class="table-wrap"><table>
        <thead><tr><th>User</th><th>Role</th><th>Gold</th><th>SVIP</th><th>Status</th><th></th></tr></thead>
        <tbody id="userRows"></tbody></table></div></div>`;
    const load = async (q = '') => {
      const d = await api(`users?q=${encodeURIComponent(q)}`);
      $('#userRows').innerHTML = d.users.map((u) => `
        <tr>
          <td>${av(u)}${esc(u.name)} <span class="muted small">SID ${u.sid}</span></td>
          <td>${roleName[u.role] || esc(u.role)}</td><td>${fmt(u.coins)}</td><td>${u.svipLevel ? 'SVIP' + u.svipLevel : '—'}</td>
          <td><span class="pill ${u.banned ? 'no' : 'ok'}">${u.banned ? 'Band' : 'Active'}</span></td>
          <td>${u.role === 'owner' ? '' : `<button class="link" data-ban="${u.sid}" data-on="${u.banned ? 0 : 1}">${u.banned ? 'Kholein' : 'Band karein'}</button>`}</td>
        </tr>`).join('') || '<tr><td colspan="6" class="muted">Koi user nahi mila</td></tr>';
      view.querySelectorAll('[data-ban]').forEach((b) => b.addEventListener('click', async () => {
        try { await api(`users/${b.dataset.ban}/ban`, { method: 'POST', body: { banned: b.dataset.on === '1' } }); load(q); } catch (err) { toast(err.message); }
      }));
    };
    $('#userSearch').addEventListener('submit', (e) => { e.preventDefault(); load(e.target.q.value.trim()); });
    await load();
  }

  async function offers(view) {
    const d = await api('/offers/all');
    const card = (o) => {
      const [a, b] = String(o.colors || '#6D3FE0,#E5487D').split(',');
      return `<div class="offer" style="background:linear-gradient(135deg,${esc(a)},${esc(b)})"><div><b>${esc(o.title)}</b>${esc(o.subtitle)}</div>${o.badge ? `<div class="bdg">${esc(o.badge)}</div>` : ''}</div>`;
    };
    view.innerHTML = `
      <div class="card stack">
        <h3>Naya offer (home slider)</h3>
        <form id="offerForm" class="form">
          <label>Title<input name="title" required maxlength="60"></label>
          <label>Subtitle<input name="subtitle" maxlength="90"></label>
          <label>Badge<input name="badge" maxlength="12" placeholder="-40%"></label>
          <label>Rang 1<input name="c1" type="color" value="#6D3FE0"></label>
          <label>Rang 2<input name="c2" type="color" value="#E5487D"></label>
          <label>Tap par kya khule<select name="action">
            <option value="recharge">Recharge</option><option value="bundle">Bundle</option><option value="store">Dukaan</option><option value="svip">SVIP</option><option value="none">Kuch nahi</option>
          </select></label>
          <label>Target<input name="target" placeholder="bundle_royal_week / frame / ride"></label>
          <label>Tarteeb<input name="sort" type="number" value="10"></label>
          <button class="btn gold">Shamil karein</button>
        </form>
      </div>
      <div class="stack" style="margin-top:14px">${d.offers.map((o) => `
        <div class="card row" style="justify-content:space-between">
          <div style="flex:1;min-width:240px">${card(o)}</div>
          <div class="row">
            <span class="pill ${o.active ? 'ok' : 'no'}">${o.active ? 'Chal raha' : 'Band'}</span>
            <button class="link" data-toggle="${o.id}" data-on="${o.active ? 0 : 1}">${o.active ? 'Band karein' : 'Chalayein'}</button>
            <button class="link" data-del="${o.id}">Hatayein</button>
          </div>
        </div>`).join('')}
      </div>`;
    $('#offerForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      const body = { title: f.title, subtitle: f.subtitle, badge: f.badge, colors: `${f.c1.toUpperCase()},${f.c2.toUpperCase()}`, action: f.action, target: f.target, sort: Number(f.sort || 0) };
      try { await api('/offers', { method: 'POST', body }); toast('Offer shamil ho gaya'); route(); } catch (err) { toast(err.message); }
    });
    view.querySelectorAll('[data-toggle]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`/offers/${b.dataset.toggle}`, { method: 'PATCH', body: { active: b.dataset.on === '1' } }); route(); } catch (err) { toast(err.message); }
    }));
    view.querySelectorAll('[data-del]').forEach((b) => b.addEventListener('click', async () => {
      if (!confirm('Ye offer hata dein?')) return;
      try { await api(`/offers/${b.dataset.del}`, { method: 'DELETE' }); route(); } catch (err) { toast(err.message); }
    }));
  }

  async function settings(view) {
    view.innerHTML = `
      <div class="card stack" style="max-width:420px">
        <h3>Password badlein</h3>
        <form id="pwForm" class="stack">
          <label>Purana password<input name="old" type="password" required></label>
          <label>Naya password<input name="password" type="password" minlength="6" required></label>
          <button class="btn gold">Badlein</button>
        </form>
      </div>`;
    $('#pwForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try { await api('password', { method: 'POST', body: Object.fromEntries(new FormData(e.target)) }); toast('Password badal gaya'); e.target.reset(); } catch (err) { toast(err.message); }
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
