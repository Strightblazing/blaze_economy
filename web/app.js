// Blaze Economy /economy menu. Everything is worked out on the server; this only shows it and sends requests.
(() => {
  const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'blaze_economy';
  const TABS = [
    ['overview', 'Overview', 'Economy overview', 'Live numbers from the last hour'],
    ['jobs', 'Jobs & pay', 'Jobs & pay', 'Recommended pay per job and grade, live from Qbox'],
    ['prices', 'Prices', 'Prices', 'Every price is minutes of work at the anchor job'],
    ['items', 'Items', 'Item scan', 'Smart suggest: free keyword rules, you approve every price'],
    ['crime', 'Crime balance', 'Crime balance', 'Drug and robbery payouts vs legal pay'],
    ['taxes', 'Taxes & city', 'Taxes & city', 'Tax rates, the city account and department budgets'],
    ['societies', 'Societies', 'Society calculator', 'Money in, money out and how long each account lasts'],
    ['flow', 'Money flow', 'Money flow', 'Large transfers, alerts and the weekly report'],
    ['history', 'History', 'History', 'Every applied version, with undo'],
    ['settings', 'Settings', 'Settings', 'Permissions, logs, shops and other scripts'],
  ];
  const S = { tab: 'overview', data: null, perm: null, busy: false, filter: 'open', search: '', society: null, plan: null };
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const money = (v) => (v == null || isNaN(v) ? '—' : (v < 0 ? '-$' : '$') + Math.round(Math.abs(v)).toLocaleString('en-US'));
  // prices under $10 to the cent (fuel per liter), the rest whole dollars
  const cents = (v) => (v != null && Math.abs(v) < 10 && v % 1 !== 0 ? "$" + (+v).toFixed(2) : money(v));
  const pct = (c) => (c.old ? ((c.new ?? 0) - c.old) / c.old * 100 : 0);
  // short form for big totals: $1.2M, $3.4B
  const short = (v) => { if (v == null || isNaN(v)) return "—"; const a = Math.abs(v); const f = (n, s) => (v < 0 ? "-$" : "$") + (+(a / n).toFixed(1)).toLocaleString("en-US") + s; return a >= 1e12 ? f(1e12, "T") : a >= 1e9 ? f(1e9, "B") : a >= 1e6 ? f(1e6, "M") : money(v); };
  const num = (v, d = 2) => (v == null || isNaN(v) ? '—' : (+v).toFixed(d).replace(/\.?0+$/, ''));
  const obj = (v) => (v && !Array.isArray(v) ? v : (Array.isArray(v) && v.length ? Object.assign({}, v) : {}));
  const arr = (v) => (Array.isArray(v) ? v : v && typeof v === 'object' ? Object.values(v) : []);
  const isOwner = () => S.perm === 'owner';

  async function post(name, body) {
    try {
      const r = await fetch(`https://${RES}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) });
      return await r.json();
    } catch (e) { return { error: String(e) }; }
  }
  function say(text, kind) { const m = $('msg'); m.textContent = text || ''; m.className = 'msg ' + (kind || ''); }

  async function load(tab) {
    if (tab) S.tab = tab;
    drawTabs();
    const t = TABS.find((x) => x[0] === S.tab);
    $('title').textContent = t[2]; $('subtitle').textContent = t[3];
    const d = await post('view', { tab: S.tab });
    if (!d || d.error) { $('body').innerHTML = `<div class="empty">${esc(d && d.error || 'No permission.')}</div>`; return; }
    S.data = d; S.perm = d.perm;
    $('foot').textContent = `v${d.version} · ${d.time} · ${d.online} online · ${d.perm}`;
    render();
  }

  async function act(action, payload, opts = {}) {
    if (S.busy) return null;
    S.busy = true;
    const res = await post('action', { action, payload });
    S.busy = false;
    if (!res || res.error) { say(res && res.error || 'Something went wrong.', 'err'); return null; }
    if (res.text && !opts.quiet) say('Staged: ' + res.text, 'ok');
    if (opts.reload !== false) await load();
    return res;
  }

  function drawTabs() {
    const staged = S.data && S.data.staged;
    $('tabs').innerHTML = TABS.map(([id, label]) => `<button class="tab ${id === S.tab ? 'on' : ''}" data-tab="${id}">${esc(label)}${id === 'overview' && staged ? '<span class="dot" title="Changes staged"></span>' : ''}</button>`).join('');
  }

  function stagedBar() {
    const d = S.data, el = $('staged');
    if (!d || !d.staged || !d.preview) { el.classList.add('hidden'); return; }
    el.classList.remove('hidden');
    el.innerHTML = `<div class="txt"><b>${arr(d.preview.staged).length} change${arr(d.preview.staged).length === 1 ? '' : 's'} staged:</b> ${esc(d.preview.text)}</div>
      <button data-act="preview">Preview</button><button data-act="discard">Discard</button>
      ${isOwner() ? '<button class="pri" data-act="applyAsk">Apply to server</button>' : '<span class="small muted">An owner applies it</span>'}`;
  }

  const tag = (status) => {
    const c = { Overpaid: 't-hi', High: 't-hi', Underpaid: 't-lo', Check: 't-lo', Medium: 't-lo', 'Needs review': 't-lo', Balanced: 't-ok', OK: 't-ok', ok: 't-ok', high: 't-hi', low: 't-lo', Anchor: 't-n' }[status] || 't-n';
    return `<span class="tag ${c}">${esc(status)}</span>`;
  };

  // ---------------------------------------------------------------- views
  function modesBar(d) {
    return `<div class="row"><span class="lbl">Mode</span>${arr(d.modes).map((m) => `<button class="pill ${m.id === d.mode ? 'on' : ''}" data-act="mode" data-id="${m.id}" title="${esc(m.desc)}">${esc(m.label)}</button>`).join('')}
      <div class="grow"></div><span class="lbl">Anchor pay</span>
      <button class="icon" data-act="anchorStep" data-delta="-${d.anchorStep}" aria-label="Lower anchor pay">−</button>
      <b class="big" style="font-size:24px;min-width:90px;text-align:center">${money(d.anchor.pay)}</b>
      <button class="icon" data-act="anchorStep" data-delta="${d.anchorStep}" aria-label="Raise anchor pay">+</button></div>
      ${d.mode === 'custom' ? customSliders(d) : ''}`;
  }
  function customSliders(d) {
    const c = obj(d.custom);
    return `<div class="card"><div class="row"><h3>Custom mode</h3>
      <label class="field"><span class="lbl">Big-ticket ×</span><input type="number" step="0.1" id="cBig" value="${c.big ?? 1}"></label>
      <label class="field"><span class="lbl">Everyday ×</span><input type="number" step="0.1" id="cEve" value="${c.everyday ?? 1}"></label>
      <label class="field"><span class="lbl">Crime vs legal ×</span><input type="number" step="0.1" id="cCri" value="${c.crime ?? 1.8}"></label>
      <button data-act="custom">Stage</button></div></div>`;
  }

  const V = {};
  V.overview = (d) => {
    const f = d.flow || {}, src = arr(f.sources);
    const infl = { High: 'red', Medium: 'amber', Low: 'green', Shrinking: 'amber' }[f.inflation] || '';
    return `${modesBar(d)}
    <div class="grid g4">
      <div class="card stat"><div class="k">Money in</div><div class="v green">${money(f.moneyIn)}</div><div class="s">last hour</div></div>
      <div class="card stat"><div class="k">Money out</div><div class="v">${money(f.moneyOut)}</div><div class="s">last hour</div></div>
      <div class="card stat"><div class="k">Net growth</div><div class="v ${f.net > 0 ? 'amber' : ''}">${f.net > 0 ? '+' : ''}${money(f.net)}</div><div class="s">${f.growthPctDay != null ? num(f.growthPctDay, 2) + '% of all money / day' : 'waiting for data'}</div></div>
      <div class="card stat"><div class="k">Inflation risk</div><div class="v ${infl}">${esc(f.inflation || 'Unknown')}</div><div class="s">${short(f.supply)} in player hands${f.supplySkipped ? ` · ${f.supplySkipped} left out` : ""}</div></div>
    </div>
    <div class="grid g4">
      <div class="card stat"><div class="k">Anchor</div><div class="v">${money(d.anchor.pay)}</div><div class="s">every ${d.anchor.interval} min · ${esc(d.anchor.label)}</div></div>
      <div class="card stat"><div class="k">Per hour</div><div class="v">${money(d.anchor.perMinute * 60)}</div><div class="s">${money(d.anchor.perMinute)} per minute of work</div></div>
      <div class="card stat"><div class="k">Starter car</div><div class="v red">${d.starterHours != null ? num(d.starterHours, 1) + ' hrs' : '—'}</div><div class="s">${money(d.starterCar)} compact</div></div>
      <div class="card stat"><div class="k">Crime vs legal pay</div><div class="v amber">${f.crimeRatio != null ? num(f.crimeRatio, 1) + '×' : '—'}</div><div class="s">target ${num(d.mults.crime, 1)}×</div></div>
    </div>
    <div class="grid g2 fill">
      <div class="card"><h3>Where money comes from</h3>
        ${src.length ? src.slice(0, 7).map((s) => `<div><div class="row between small"><span>${esc(s.label)}</span><b>${num(s.pct, 0)}% · ${money(s.amount)}</b></div><div class="bar"><i class="${s.cat === 'drugs' || s.cat === 'robbery' ? 'crime' : ''}" style="width:${Math.min(100, s.pct)}%"></i></div></div>`).join('') : '<div class="muted small">No money has moved in the last hour.</div>'}
      </div>
      <div class="card"><h3>Flags</h3>
        ${arr(d.flags).map((x) => `<div class="flag">${tag(x.level)}<span>${esc(x.text)}</span></div>`).join('')}
        <div class="grow"></div>
        <div class="row" style="justify-content:flex-end"><button data-act="export">Export config</button></div>
      </div>
    </div>`;
  };

  V.jobs = (d) => {
    const a = obj(d.anchorCfg), jobs = arr(d.jobs), exempt = obj(d.exempt);
    const jobOpts = jobs.map((j) => `<option value="${esc(j.job)}" ${j.job === a.job ? 'selected' : ''}>${esc(j.label)}</option>`).join('');
    const sel = jobs.find((j) => j.job === a.job);
    const gradeOpts = sel ? arr(sel.grades).map((g) => `<option value="${g.level}" ${g.level == a.grade ? 'selected' : ''}>${esc(g.name)} (${money(g.current)})</option>`).join('') : '';
    return `<div class="card"><div class="row">
      <label class="field"><span class="lbl">Anchor from</span><select id="aSrc"><option value="fixed" ${a.source === 'fixed' || !a.source ? 'selected' : ''}>A set amount</option><option value="job" ${a.source === 'job' ? 'selected' : ''}>A job and grade</option><option value="entry" ${a.source === 'entry' ? 'selected' : ''}>Average entry-level pay</option></select></label>
      <label class="field"><span class="lbl">Pay</span><input type="number" id="aPay" value="${a.pay ?? d.anchor.pay}"></label>
      <label class="field"><span class="lbl">Job</span><select id="aJob">${jobOpts}</select></label>
      <label class="field"><span class="lbl">Grade</span><select id="aGrade">${gradeOpts}</select></label>
      <label class="field"><span class="lbl">Every (min)</span><input type="number" id="aInt" value="${a.interval ?? 10}"></label>
      <button data-act="anchor">Stage anchor</button></div>
      <div class="row"><label class="field"><span class="lbl">Pay rise per grade %</span><input type="number" id="gStep" value="${Math.round((d.gradeStep ?? 0.15) * 100)}"></label>
      <button data-act="gradeStep">Stage grade step</button></div>
      <div class="small muted">Now: ${money(d.anchor.pay)} every ${d.anchor.interval} min (${esc(d.anchor.label)}). Recommended = base entry pay × tier × (1 + grade step) ^ grade position.</div></div>
    <table class="t"><thead><tr><th>Job</th><th>Tier</th><th>Grade</th><th class="num">Current</th><th class="num">Recommended</th><th>Status</th><th>No income tax</th></tr></thead><tbody>
    ${jobs.map((j) => arr(j.grades).map((g, i) => `<tr>${i === 0 ? `<td rowspan="${arr(j.grades).length}"><b>${esc(j.label)}</b><div class="small muted">${esc(j.job)}${j.type ? ' · ' + esc(j.type) : ''}</div></td>
      <td rowspan="${arr(j.grades).length}"><select data-tier="${esc(j.job)}">${arr(d.tiers).map((t) => `<option value="${t.id}" ${t.id === j.tier ? 'selected' : ''}>${esc(t.label)} ×${t.mult}</option>`).join('')}</select></td>` : ''}
      <td>${esc(g.name)}${g.isboss ? ' <span class="small muted">boss</span>' : ''}</td><td class="num">${money(g.current)}</td><td class="num"><b>${money(g.recommended)}</b></td><td>${tag(g.status)}</td>
      ${i === 0 ? `<td rowspan="${arr(j.grades).length}"><input type="checkbox" data-exempt="${esc(j.job)}" ${exempt[j.job] ? 'checked' : ''}></td>` : ''}</tr>`).join('')).join('')}
    </tbody></table>
    <div class="small muted">Job pay is read-only here: Export config gives the recommended payment per grade to paste into qbx_core/shared/jobs.lua.</div>`;
  };

  function priceRow(it) {
    const changed = it.live != null && it.live !== it.price;
    return `<div class="it"><span class="name" title="${esc(it.id)}">${esc(it.label)}${it.edited ? '<span class="edited">edited</span>' : ''}</span>
      <input type="number" step="0.05" value="${num(it.minutes, 2)}" data-min="${esc(it.id)}" aria-label="Minutes of work for ${esc(it.label)}" title="Minutes of work">
      <span class="p"><span class="price">${money(it.price)}</span>${changed ? `<span class="was">${money(it.live)}</span>` : ''}</span></div>`;
  }
  function categoryCards(cats, search) {
    const q = (search || '').toLowerCase();
    return `<div class="cards">${cats.map((c) => {
      const items = arr(c.items).filter((it) => !q || it.label.toLowerCase().includes(q) || it.id.toLowerCase().includes(q));
      if (!items.length) return '';
      const kind = { big: ['Big ticket', 't-lo'], crime: ['Illegal', 't-hi'], everyday: ['Everyday', 't-n'] }[c.kind] || ['', 't-n'];
      return `<div class="card"><div class="row between"><h3>${esc(c.label)}</h3><span class="tag ${kind[1]}">${kind[0]}</span></div>
        <div class="row between small muted"><span>Item</span><span>Minutes · Price</span></div>${items.map(priceRow).join('')}</div>`;
    }).join('')}</div>`;
  }

  V.prices = (d) => {
    const p = d.prices;
    return `<div class="row"><input id="search" placeholder="Search prices" value="${esc(S.search)}" style="width:260px">
      <span class="small muted">Change minutes of work and press Enter to stage. ${money(d.anchor.perMinute)} per minute · mode ${esc(d.mode)}.</span></div>
      ${categoryCards(arr(p.categories), S.search)}
      <div class="card"><h3>Item price generator</h3><div class="row">
        <input id="genText" placeholder="Describe an item, e.g. large iced coffee with caffeine" style="flex:1">
        <select id="genPlace"><option value="store">Store</option><option value="vending">Vending</option><option value="restaurant">Restaurant</option></select>
        <button class="pri" data-act="generate">Suggest</button></div><div id="genOut" class="small"></div></div>
      <div class="card"><h3>Vehicles by class</h3><div class="small muted">Recommended price for a typical car in each Qbox vehicles.lua category. Single cars are compared in Settings > Qbox vehicles.lua.</div>
        <div class="cards">${arr(p.classes).map((c) => `<div class="row between small"><span>${esc(c.id)} <span class="muted">${c.minutes} min</span></span><b class="price">${money(c.price)}</b></div>`).join('')}</div></div>
      ${arr(p.disabled).length ? `<div class="card"><h3>Switched off</h3>${arr(p.disabled).map((x) => `<div class="row between"><span>${esc(x.label)}</span><button class="sm" data-act="enable" data-id="${esc(x.id)}">Switch on</button></div>`).join('')}</div>` : ''}`;
  };

  V.items = (d) => {
    const all = arr(d.items);
    const counts = { open: 0, review: 0, approved: 0, skipped: 0 };
    all.forEach((s) => { if (s.approved) counts.approved++; else if (s.skipped) counts.skipped++; else { counts.open++; if (s.confidence === 'Needs review') counts.review++; } });
    const show = all.filter((s) => S.filter === 'approved' ? s.approved : S.filter === 'skipped' ? s.skipped && !s.approved : S.filter === 'review' ? !s.approved && !s.skipped && s.confidence === 'Needs review' : !s.approved && !s.skipped)
      .filter((s) => !S.search || (s.label + ' ' + s.name).toLowerCase().includes(S.search.toLowerCase()));
    const f = (id, label) => `<button class="pill ${S.filter === id ? 'on' : ''}" data-act="filter" data-id="${id}">${label} (${counts[id]})</button>`;
    return `<div class="row">${f('open', 'To review')}${f('review', 'Needs review')}${f('approved', 'Approved')}${f('skipped', 'Skipped')}
      <input id="search" placeholder="Search items" value="${esc(S.search)}" style="width:200px"><div class="grow"></div>
      <span class="small muted">${d.learned} learned fixes</span><button class="pri" data-act="approveAll">Approve all</button></div>
      <table class="t"><thead><tr><th>Item</th><th>Detected</th><th class="num">Shop price</th><th class="num">Suggested</th><th>Confidence</th><th></th></tr></thead><tbody>
      ${show.slice(0, 300).map((s) => `<tr><td><b>${esc(s.label)}</b><div class="small muted">${esc(s.name)}</div></td>
        <td>${esc(cat(d, s.cat))}${s.sub ? ' · ' + esc(s.sub) : ''}<div class="small muted">${[s.size !== 'Regular' ? s.size : '', s.quality !== 'Standard' ? s.quality : '', s.effect || '', s.hunger ? 'hunger +' + s.hunger + '%' : '', s.thirst ? 'thirst +' + s.thirst + '%' : '', s.sold || ''].filter(Boolean).map(esc).join(' · ')}</div></td>
        <td class="num">${money(s.current)}</td><td class="num"><span class="price">${s.price ? money(s.price) : '—'}</span></td><td>${tag(s.confidence)}</td>
        <td class="num"><div class="row" style="justify-content:flex-end;flex-wrap:nowrap">${!s.approved && s.price ? `<button class="sm" data-act="approve" data-id="${esc(s.name)}">Approve</button>` : ''}
          <button class="sm" data-act="editItem" data-id="${esc(s.name)}">Edit</button>
          ${s.approved ? `<button class="sm" data-act="unapprove" data-id="${esc(s.name)}">Remove</button>` : s.skipped ? `<button class="sm" data-act="unskip" data-id="${esc(s.name)}">Unskip</button>` : `<button class="sm ghost" data-act="skip" data-id="${esc(s.name)}">Skip</button>`}</div></td></tr>`).join('')}
      </tbody></table>${show.length > 300 ? `<div class="small muted">Showing 300 of ${show.length}. Search to narrow it down.</div>` : ''}${!show.length ? '<div class="empty">Nothing here.</div>' : ''}`;
  };
  const cat = (d, id) => (arr(d.categories).find((c) => c.id === id) || { label: id }).label;

  V.crime = (d) => {
    const f = d.flow || {}, target = d.mults.crime, ratio = f.crimeRatio;
    return `<div class="grid g3">
      <div class="card stat"><div class="k">Crime vs legal pay (last hour)</div><div class="v ${ratio != null && ratio > target * 1.3 ? 'red' : 'amber'}">${ratio != null ? num(ratio, 1) + '×' : '—'}</div><div class="s">crime earned per player vs paychecks per player</div></div>
      <div class="card stat"><div class="k">Target for ${esc(d.mode)}</div><div class="v">${num(target, 1)}×</div><div class="s">crime should out-earn legal pay but carry risk</div></div>
      <div class="card stat"><div class="k">Legal pay</div><div class="v">${money(d.anchor.perMinute * 60)}/hr</div><div class="s">at the anchor job</div></div></div>
      <div class="card"><div class="bar" style="height:10px"><i class="warn" style="width:${Math.min(100, (ratio || 0) / 4 * 100)}%"></i></div><div class="small muted">Bar: measured ratio out of 4×. Target ${num(target, 1)}×. Raise or lower payouts below (minutes of work), or change the mode.</div></div>
      ${categoryCards(arr(d.crime), '')}`;
  };

  V.taxes = (d) => {
    const t = obj(d.taxes), sug = obj(d.suggested), b = obj(d.budget), shares = obj(b.shares), fixed = obj(b.fixed), city = d.city || {};
    const depts = Array.from(new Set([...Object.keys(shares), ...Object.keys(fixed)]));
    const jobOpts = arr(d.jobList).map((j) => `<option value="${esc(j.id)}">${esc(j.label)}</option>`).join('');
    const shareTotal = depts.reduce((a, k) => a + (+shares[k] || 0), 0);
    return `<div class="grid g4">
      <div class="card stat"><div class="k">City account (${esc(city.account)})</div><div class="v">${money(city.balance)}</div><div class="s">${esc(city.bank)}</div></div>
      <div class="card stat"><div class="k">Taken in since last payout</div><div class="v">${money(city.pending)}</div><div class="s">paid out daily at ${b.payoutHour ?? 6}:00</div></div>
      <div class="card stat"><div class="k">City income</div><div class="v">${money(city.perDay)}</div><div class="s">per day, last 7 days</div></div>
      <div class="card stat"><div class="k">Money growth</div><div class="v">${d.growth != null ? num(d.growth, 2) + '%' : '—'}</div><div class="s">per day · suggestion ×${num(d.factor, 2)}</div></div></div>
    <table class="t"><thead><tr><th>Tax</th><th>How it's charged</th><th class="num">Rate</th><th class="num">Suggested (${esc(d.mode)})</th><th class="num">Last 7 days</th></tr></thead><tbody>
      ${arr(d.kinds).map((k) => { const c = arr(d.collected).find((x) => x.kind === k.id); return `<tr><td><b>${esc(k.label)}</b></td><td class="small">${esc(k.how)}${k.id === 'transfer' ? ' <span class="red">· off: Renewed-Banking has no transfer hook</span>' : ''}</td>
        <td class="num"><input type="number" step="0.25" data-tax="${k.id}" value="${t[k.id] ?? 0}"> ${esc(k.unit)}</td><td class="num">${sug[k.id] ?? '—'}%</td><td class="num">${c ? money(c.total) : '—'}</td></tr>`; }).join('')}
    </tbody></table>
    <div class="row"><button data-act="suggestTaxes">Use the ${esc(d.mode)} rates</button><button data-act="suggestTaxesGrowth">Use growth-adjusted rates</button>
      ${isOwner() ? '<div class="grow"></div><button data-act="runWeeklyTax">Run weekly vehicle + property tax now</button>' : ''}</div>
    <div class="card"><div class="row between"><h3>Department budgets</h3><div class="row">
      <select id="bMode"><option value="share" ${b.mode !== 'fixed' ? 'selected' : ''}>Share of city income</option><option value="fixed" ${b.mode === 'fixed' ? 'selected' : ''}>Fixed $ per day</option></select>
      ${isOwner() ? '<button data-act="runBudget">Pay budgets now</button>' : ''}</div></div>
      <table class="t"><thead><tr><th>Department (society account)</th><th class="num">Share %</th><th class="num">Fixed $/day</th><th></th></tr></thead><tbody id="bRows">
      ${depts.map((k) => `<tr data-dept="${esc(k)}"><td>${esc(k)}</td><td class="num"><input type="number" data-share value="${shares[k] ?? 0}"></td><td class="num"><input type="number" data-fixed value="${fixed[k] ?? 0}" style="width:110px"></td><td class="num"><button class="sm ghost" data-act="rmDept">Remove</button></td></tr>`).join('')}
      </tbody></table>
      <div class="row"><select id="bAdd">${jobOpts}</select><button class="sm" data-act="addDept">Add department</button>
        <span class="small muted">Reserve (what stays in the city account): ${Math.max(0, 100 - shareTotal)}%</span><div class="grow"></div>
        <label class="field"><span class="lbl">Keep at least $</span><input type="number" id="bReserve" value="${b.keepReserve ?? 0}" style="width:120px"></label>
        <label class="field"><span class="lbl">Payout hour</span><input type="number" id="bHour" value="${b.payoutHour ?? 6}"></label>
        <button data-act="budget">Stage budgets</button></div></div>
    <div class="small muted">Tax-exempt jobs are set in Jobs & pay. Every tax is logged and shown on receipts ("$120 + $7 tax").</div>`;
  };

  function planForm(p) {
    const inc = obj(p.income), exp = obj(p.expenses);
    const fld = (group, k, label, v) => `<label class="field"><span class="lbl">${label}</span><input type="number" data-plan="${group}.${k}" value="${v ?? 0}"></label>`;
    return `<div class="card"><h3>Staff</h3><table class="t"><thead><tr><th>Grade</th><th class="num">People</th><th class="num">Paycheck</th></tr></thead><tbody>
      ${arr(p.grades).map((g, i) => `<tr><td>${esc(g.label)}</td><td class="num"><input type="number" data-grade="${i}.count" value="${g.count ?? 0}"></td><td class="num"><input type="number" data-grade="${i}.pay" value="${g.pay ?? 0}"></td></tr>`).join('')}
      </tbody></table>
      <div class="row">${fld('', 'hours', 'Hours on duty / day', p.hours)}${fld('', 'interval', 'Paycheck every (min)', p.interval)}
        <label class="row small"><input type="checkbox" data-plan=".paidBySociety" ${p.paidBySociety ? 'checked' : ''}> Paychecks come from this account</label></div></div>
      <div class="grid g2"><div class="card"><h3>Income per day</h3><div class="row">${fld('income', 'bills', 'Bills collected', inc.bills)}${fld('income', 'fines', 'Fines', inc.fines)}${fld('income', 'budget', 'City budget', inc.budget)}${fld('income', 'sales', 'Business sales', inc.sales)}</div></div>
      <div class="card"><h3>Expenses per day</h3><div class="row">${fld('expenses', 'vehicles', 'Vehicles', exp.vehicles)}${fld('expenses', 'restock', 'Restocking', exp.restock)}${fld('expenses', 'fuel', 'Fuel', exp.fuel)}${fld('expenses', 'repairs', 'Repairs', exp.repairs)}${fld('expenses', 'uniforms', 'Uniforms', exp.uniforms)}</div></div></div>
      <div class="card"><div class="row between"><h3>Products (player businesses)</h3><button class="sm" data-act="addProduct">Add product</button></div>
      ${arr(p.products).map((x, i) => `<div class="row"><input data-prod="${i}.label" value="${esc(x.label || '')}" placeholder="Item"><label class="field"><span class="lbl">Sell $</span><input type="number" data-prod="${i}.sell" value="${x.sell ?? 0}"></label><label class="field"><span class="lbl">Wholesale $</span><input type="number" data-prod="${i}.cost" value="${x.cost ?? 0}"></label><label class="field"><span class="lbl">Sold / day</span><input type="number" data-prod="${i}.perDay" value="${x.perDay ?? 0}"></label><button class="sm ghost" data-act="rmProduct" data-id="${i}">Remove</button></div>`).join('') || '<div class="small muted">None. Add the items a restaurant or shop sells to see margins and break-even.</div>'}</div>`;
  }
  function planResult(r) {
    if (!r) return '';
    return `<div class="card"><h3>Result</h3><div class="grid g4">
      <div class="stat"><div class="k">Per day</div><div class="v ${r.daily < 0 ? 'red' : 'green'}">${money(r.daily)}</div></div>
      <div class="stat"><div class="k">Per week</div><div class="v">${money(r.weekly)}</div></div>
      <div class="stat"><div class="k">Runway</div><div class="v">${r.runwayDays != null ? num(r.runwayDays, 1) + ' days' : '∞'}</div></div>
      <div class="stat"><div class="k">Starting balance</div><div class="v">${money(r.startingBalance)}</div></div></div>
      <div class="kv"><span>Payroll per day${r.payrollCost ? '' : ' (paid by the server)'}</span><b>${money(r.payroll)}</b><span>Income per day</span><b>${money(r.income)}</b><span>Expenses per day</span><b>${money(r.expenses)}</b>
      <span>City budget to break even</span><b>${money(r.breakEvenBudget)}</b>${r.breakEvenSales != null ? `<span>Sales per day to break even</span><b>${r.breakEvenSales}</b>` : ''}</div>
      ${arr(r.products).map((x) => `<div class="row between small"><span>${esc(x.label)}</span><span>margin ${money(x.margin)} (${num(x.pct, 0)}%)</span></div>`).join('')}
      <div><b>${esc(r.advice)}</b>${r.ownerProfits != null ? ` <span class="${r.ownerProfits ? 'green' : 'red'}">${r.ownerProfits ? 'The owner makes money at these prices.' : 'The owner loses money at these prices.'}</span>` : ''}</div></div>`;
  }
  V.societies = (d) => {
    const list = arr(d.societies);
    if (!S.society || !list.find((s) => s.job === S.society)) S.society = list[0] && list[0].job;
    const cur = list.find((s) => s.job === S.society);
    if (cur && (!S.plan || S.plan.job !== cur.job)) S.plan = { job: cur.job, plan: JSON.parse(JSON.stringify(cur.plan)), result: cur.result };
    return `<div class="small muted">Paychecks are paid by ${d.paycheckSociety ? 'each society account' : 'the server'} (qbx_core paycheckSociety = ${d.paycheckSociety}). City income ${money(d.cityPerDay)}/day.</div>
      <div class="split"><div class="list scroll">${list.map((s) => `<button class="${s.job === S.society ? 'on' : ''}" data-act="society" data-id="${esc(s.job)}"><span>${esc(s.label)}${s.department ? ' <span class="small muted">dept</span>' : ''}</span><span class="${s.result.daily < 0 ? 'red' : 'green'} small">${money(s.result.daily)}</span></button>`).join('')}</div>
      <div class="list">${cur ? `<div class="row between"><h2>${esc(cur.label)}</h2><span class="muted">Balance ${money(cur.plan.balance)}</span></div>${planForm(S.plan.plan)}<div id="planOut">${planResult(S.plan.result)}</div>
        <div class="row"><button class="pri" data-act="savePlan">Save plan</button><button data-act="resetPlan">Reset to live numbers</button></div>` : '<div class="empty">No jobs.</div>'}</div></div>`;
  };

  V.flow = (d) => {
    const f = d.flow || {}, r = d.report;
    return `<div class="grid g3"><div class="card stat"><div class="k">Money in (hour)</div><div class="v green">${money(f.moneyIn)}</div></div><div class="card stat"><div class="k">Money out (hour)</div><div class="v">${money(f.moneyOut)}</div></div><div class="card stat"><div class="k">Net</div><div class="v">${money(f.net)}</div></div></div>
      <div class="grid g2"><div class="card"><h3>Alerts</h3>${arr(d.alerts).length ? arr(d.alerts).slice(0, 15).map((a) => `<div class="flag">${tag('High')}<span><b>${esc(a.title)}</b> · ${esc(a.who)}<br><span class="small">${esc(a.text)}</span> <span class="small muted">${new Date(a.t * 1000).toLocaleTimeString()}</span></span></div>`).join('') : '<div class="small muted">No alerts since the server started.</div>'}</div>
      <div class="card"><h3>Large money changes (last hour)</h3>${arr(f.large).length ? arr(f.large).map((e) => `<div class="row between small"><span>${esc(e.who)} · ${esc(e.reason || e.cat)}</span><b class="${e.dir === 'in' ? 'green' : ''}">${e.dir === 'in' ? '+' : '-'}${money(e.amount)}</b></div>`).join('') : '<div class="small muted">None.</div>'}
        <h3>From scripts (LogMoney)</h3>${arr(f.scripts).length ? arr(f.scripts).map((e) => `<div class="row between small"><span>${esc(e.reason || e.cat)}</span><b>${e.dir === 'in' ? '+' : '-'}${money(e.amount)}</b></div>`).join('') : '<div class="small muted">None.</div>'}</div></div>
      <div class="card"><div class="row between"><h3>Weekly report</h3><button data-act="report">Build report now</button></div>
      ${r ? `<div class="kv"><span>Money in (7 days)</span><b>${money(r.moneyIn)}</b><span>Money out</span><b>${money(r.moneyOut)}</b><span>Net</span><b>${money(r.net)}</b><span>Trend</span><b>${r.trend != null ? num(r.trend, 1) + '% of all money' : '—'}</b></div>
        <div class="grid g2"><div><div class="lbl">Biggest sources</div>${arr(r.byCat).filter((x) => x.direction === 'in').slice(0, 6).map((x) => `<div class="row between small"><span>${esc(x.category)}</span><b>${money(x.total)}</b></div>`).join('')}</div>
        <div><div class="lbl">Richest players</div>${arr(r.richest).map((p) => `<div class="row between small"><span>${esc(p.firstname)} ${esc(p.lastname)}</span><b>${money(p.total)}</b></div>`).join('')}</div></div>` : '<div class="small muted">Sent to Discord every week; build one now to see it here.</div>'}</div>`;
  };

  V.history = (d) => {
    const h = arr(d.history).slice().reverse();
    return `<div class="row"><span>Live: <b>v${d.version}</b></span><div class="grow"></div>${isOwner() ? '<button class="pri" data-act="undo">Undo last change</button>' : ''}</div>
      <table class="t"><thead><tr><th>Version</th><th>When</th><th>Who</th><th>What</th><th></th></tr></thead><tbody>
      ${h.map((v) => `<tr><td><b>v${v.version}</b>${v.version === d.version ? ' ' + tag('Live') : ''}</td><td class="small">${new Date(v.at * 1000).toLocaleString()}</td><td class="small">${esc(v.by)}</td><td class="small">${esc(v.summary || '')}${v.reason ? `<div class="muted">${esc(v.reason)}</div>` : ''}</td>
        <td class="num">${isOwner() && v.version !== d.version ? `<button class="sm" data-act="restore" data-id="${v.version}">Restore</button>` : ''}</td></tr>`).join('') || '<tr><td colspan="5" class="muted">Nothing applied yet.</td></tr>'}</tbody></table>
      <div class="card"><h3>Audit log</h3>${arr(d.audit).map((a) => `<div class="row between small"><span><b>${esc(a.action)}</b> ${esc(a.summary || '')}</span><span class="muted">${esc(a.actor)} · ${new Date(a.t * 1000).toLocaleString()}</span></div>`).join('') || '<div class="small muted">Empty.</div>'}</div>`;
  };

  V.settings = (d) => {
    const s = d.settings || {}, sb = obj(s.sellBack), st = obj(s.starter), perms = obj(s.perms);
    return `<div class="grid g2"><div class="card"><h3>Prices into other scripts</h3>
        <label class="row"><input type="checkbox" id="sShops" ${s.applyShops ? 'checked' : ''}> ox_inventory shop prices follow the economy (on Apply)</label>
        <div class="row"><label class="field"><span class="lbl">Pawn sell-back %</span><input type="number" id="sPawn" value="${sb.pawn ?? 40}"></label>
        <label class="field"><span class="lbl">Vehicle sell-back %</span><input type="number" id="sVeh" value="${sb.vehicle ?? 60}"></label>
        <label class="field"><span class="lbl">Starter cash</span><input type="number" id="sCash" value="${st.cash ?? 0}"></label>
        <label class="field"><span class="lbl">Starter bank</span><input type="number" id="sBank" value="${st.bank ?? 0}"></label>
        <label class="field"><span class="lbl">Paycheck every (min)</span><input type="number" id="sInt" value="${s.interval ?? 10}"></label></div>
        <div class="small muted">Starter money is used by qbx_core's money.moneyTypes (config/server.lua); the paycheck interval should match its paycheckTimeout.</div>
        <div><button data-act="settings">Stage settings</button></div></div>
      <div class="card"><h3>Status</h3><div class="kv">
        <span>Discord audit log</span><b class="${s.discord && s.discord.audit ? 'green' : 'red'}">${s.discord && s.discord.audit ? 'on' : 'off (no blaze_economy_webhook)'}</b>
        <span>Discord alerts</span><b class="${s.discord && s.discord.alerts ? 'green' : 'red'}">${s.discord && s.discord.alerts ? 'on' : 'off (no blaze_economy_alerts_webhook)'}</b>
        <span>Income tax on paychecks</span><b class="${s.incomeHook ? 'green' : 'amber'}">${s.incomeHook ? 'hooked' : 'not hooked (README)'}</b>
        <span>Paychecks paid from society</span><b>${s.paycheckSociety ? 'yes' : 'no'}</b>
        <span>Owner ACE</span><b>${esc(perms.owner)}</b><span>Staff ACE</span><b>${esc(perms.staff)}</b><span>You are</span><b>${esc(d.perm)}</b></div>
        <div class="small muted">Webhook URLs live in server.cfg only and never reach the game.</div></div></div>
      ${arr(d.adapters).map((a) => `<div class="card"><div class="row between"><h3>${esc(a.label)}</h3><span class="small muted">${esc(a.applyNote || '')}</span></div>
        ${arr(a.notes).map((n) => `<div class="small muted">${esc(n)}</div>`).join('')}
        ${arr(a.rows).length ? `<div class="scroll" style="max-height:260px"><table class="t"><thead><tr><th>Item</th><th class="num">Current</th><th class="num">Recommended</th><th></th></tr></thead><tbody>
        ${arr(a.rows).slice(0, 400).map((r) => `<tr><td class="small">${esc(r.label)}</td><td class="num">${money(r.current)}</td><td class="num">${money(r.recommended)}</td><td>${r.note ? tag(r.note) : ''}</td></tr>`).join('')}</tbody></table></div>` : '<div class="small muted">Nothing to show.</div>'}</div>`).join('')}`;
  };

  function render() {
    const d = S.data;
    try { $('body').innerHTML = (V[S.tab] || V.overview)(d); } catch (e) { $('body').innerHTML = `<div class="empty">Could not draw this tab: ${esc(e.message)}</div>`; }
    drawTabs(); stagedBar();
  }

  // ---------------------------------------------------------------- modals
  function modal(html) { $('modalBox').innerHTML = html; $('modal').classList.remove('hidden'); }
  function closeModal() { $('modal').classList.add('hidden'); }

  async function showPreview(apply) {
    const p = await act('preview', {}, { reload: false, quiet: true });
    if (!p) return;
    // prices that change something players pay today first (biggest change first), then ones nothing prices yet
    const ch = arr(p.changes).slice().sort((a, b) => ((a.old == null) - (b.old == null)) || (Math.abs(pct(b)) - Math.abs(pct(a))));
    const row = (c) => {
      const d = pct(c);
      return `<tr><td>${esc(c.label)}${c.from ? `<div class="small muted">${esc(c.from)}</div>` : ''}</td>
        <td class="num">${c.old == null ? '<span class="muted">not priced today</span>' : cents(c.old)}</td>
        <td class="num"><b>${c.new == null ? 'removed' : cents(c.new)}</b></td>
        <td class="num ${d > 0 ? 'red' : d < 0 ? 'green' : 'muted'}">${c.old == null || c.new == null ? '' : (d > 0 ? '+' : '') + Math.round(d) + '%'}</td></tr>`;
    };
    modal(`<h2>${apply ? 'Apply to server' : 'Preview'}</h2><div><b>${esc(p.text)}</b></div>
      <div class="small muted">${arr(p.staged).map((c) => esc(c.text) + ' · ' + esc(c.by)).join('<br>')}</div>
      ${ch.length ? `<div class="changes"><table class="t"><thead><tr><th>Price</th><th class="num">Now</th><th class="num">After apply</th><th class="num">Change</th></tr></thead><tbody>${ch.map(row).join('')}</tbody></table></div>` : '<div class="muted">No price changes.</div>'}
      ${p.truncated ? '<div class="small muted">Only the first 200 are listed.</div>' : ''}
      ${apply ? `<label class="field"><span class="lbl">Why (saved in History and the audit log)</span><input id="reason" placeholder="e.g. fuel too cheap"></label>
        <div class="small muted">Applying saves the old set to History, writes prices.json, tells every script and logs it to Discord.</div>` : ''}
      <div class="row" style="justify-content:flex-end"><button data-act="closeModal">Cancel</button>${apply ? '<button class="pri" data-act="apply">Apply</button>' : isOwner() ? '<button class="pri" data-act="applyAsk">Apply…</button>' : ''}</div>`);
  }

  function editItem(name) {
    const s = arr(S.data.items).find((x) => x.name === name);
    if (!s) return;
    const cats = arr(S.data.categories).map((c) => `<option value="${c.id}" ${c.id === s.cat ? 'selected' : ''}>${esc(c.label)}</option>`).join('');
    modal(`<h2>${esc(s.label)}</h2><div class="small muted">${esc(s.name)}${s.description ? ' · ' + esc(s.description) : ''}</div>
      <div class="row"><label class="field"><span class="lbl">Category</span><select id="eCat">${cats}</select></label>
      <label class="field"><span class="lbl">Sub-category</span><input id="eSub" value="${esc(s.sub || '')}"></label>
      <label class="row"><input type="checkbox" id="eFood" ${s.food ? 'checked' : ''}> Food / drink</label></div>
      <div class="row"><label class="field"><span class="lbl">Hunger %</span><input type="number" id="eHun" value="${s.hunger || 0}"></label>
      <label class="field"><span class="lbl">Thirst %</span><input type="number" id="eThi" value="${s.thirst || 0}"></label>
      <label class="field"><span class="lbl">Sold at</span><select id="ePlace"><option value="store">Store</option><option value="vending">Vending</option><option value="restaurant">Restaurant</option></select></label>
      <label class="row"><input type="checkbox" id="eFx" ${s.effect ? 'checked' : ''}> Extra effect (+25%)</label></div>
      <div class="row"><label class="field"><span class="lbl">Minutes of work (not food)</span><input type="number" step="0.1" id="eMin" value="${num(s.minutes, 2)}"></label>
      <label class="field"><span class="lbl">Or a fixed price $</span><input type="number" id="ePrice" placeholder="optional"></label></div>
      <div class="small muted">Your fix is remembered: items with the same key words get it next time.</div>
      <div class="row" style="justify-content:flex-end"><button data-act="closeModal">Cancel</button><button class="pri" data-act="saveItem" data-id="${esc(name)}">Stage</button></div>`);
  }

  async function showExport() {
    const e = await act('export', {}, { reload: false, quiet: true });
    if (!e) return;
    modal(`<h2>Export config</h2>
      <div class="small ${e.staged ? 'amber' : 'muted'}">${e.staged ? 'This includes your staged changes. They are not applied: copying them changes nothing in game.' : 'Live prices. Copy anything and set it by hand; nothing here changes the game.'} If Copy doesn't work, click in a box, then Ctrl+A and Ctrl+C.</div>
      <div class="row between"><span class="lbl">Suggested item prices (every item, approved or not)</span><button class="sm" data-act="copy" data-id="xItems">Copy</button></div><textarea id="xItems" rows="8" readonly>${esc(e.items)}</textarea>
      <div class="row between"><span class="lbl">Config.Economy (Lua)</span><button class="sm" data-act="copy" data-id="xLua">Copy</button></div><textarea id="xLua" rows="8" readonly>${esc(e.lua)}</textarea>
      <div class="row between"><span class="lbl">prices.json</span><button class="sm" data-act="copy" data-id="xJson">Copy</button></div><textarea id="xJson" rows="6" readonly>${esc(e.json)}</textarea>
      <div class="row between"><span class="lbl">Recommended pay per job grade (for jobs.lua)</span><button class="sm" data-act="copy" data-id="xPay">Copy</button></div><textarea id="xPay" rows="6" readonly>${esc(e.pay)}</textarea>
      <div class="row" style="justify-content:flex-end"><button data-act="closeModal">Close</button></div>`);
  }

  function readPlan() {
    const p = S.plan && S.plan.plan;
    if (!p) return null;
    document.querySelectorAll('[data-plan]').forEach((el) => {
      const [g, k] = el.dataset.plan.split('.');
      const v = el.type === 'checkbox' ? el.checked : +el.value || 0;
      if (g) { p[g] = obj(p[g]); p[g][k] = v; } else p[k] = v;
    });
    p.grades = arr(p.grades);
    document.querySelectorAll('[data-grade]').forEach((el) => { const [i, k] = el.dataset.grade.split('.'); p.grades[+i][k] = +el.value || 0; if (k === 'count') p.grades[+i].manualCount = true; });
    p.products = arr(p.products);
    document.querySelectorAll('[data-prod]').forEach((el) => { const [i, k] = el.dataset.prod.split('.'); p.products[+i][k] = k === 'label' ? el.value : +el.value || 0; });
    return p;
  }

  function copyText(id, btn) {
    const el = $(id); if (!el) return;
    el.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    if (ok) post('copied', { what: 'Text' }); else say('Copy is blocked here: the text is selected, press Ctrl+C.', 'err');
    if (btn) { btn.textContent = ok ? 'Copied' : 'Press Ctrl+C'; setTimeout(() => (btn.textContent = 'Copy'), 2000); }
  }

  // ---------------------------------------------------------------- events
  document.addEventListener('click', async (e) => {
    const tabBtn = e.target.closest('[data-tab]');
    if (tabBtn) { say(''); S.search = ''; return load(tabBtn.dataset.tab); }
    const b = e.target.closest('[data-act]');
    if (!b) { if (e.target.id === 'modal') closeModal(); return; }
    const a = b.dataset.act, id = b.dataset.id;
    const val = (x) => ($(x) ? $(x).value : undefined);
    switch (a) {
      case 'close': return post('close');
      case 'closeModal': return closeModal();
      case 'mode': return act('mode', { mode: id });
      case 'anchorStep': return act('anchorStep', { delta: +b.dataset.delta });
      case 'custom': return act('custom', { big: +val('cBig'), everyday: +val('cEve'), crime: +val('cCri') });
      case 'anchor': return act('anchor', { source: val('aSrc'), pay: +val('aPay'), job: val('aJob'), grade: +val('aGrade'), interval: +val('aInt') });
      case 'gradeStep': return act('gradeStep', { value: (+val('gStep') || 0) / 100 });
      case 'enable': return act('disable', { id, off: false });
      case 'filter': S.filter = id; return render();
      case 'approve': return act('approve', { names: [id] });
      case 'approveAll': return act('approve', { all: true });
      case 'unapprove': return act('disable', { id, off: true });
      case 'skip': return act('skip', { name: id });
      case 'unskip': return act('skip', { name: id, unskip: true });
      case 'editItem': return editItem(id);
      case 'saveItem': {
        const fix = { cat: val('eCat'), sub: val('eSub') || undefined, food: $('eFood').checked ? (val('eThi') > 0 && !(val('eHun') > 0) ? 'drink' : 'food') : undefined,
          hunger: +val('eHun'), thirst: +val('eThi'), place: val('ePlace'), effect: $('eFx').checked, minutes: +val('eMin'), price: val('ePrice') ? +val('ePrice') : undefined };
        closeModal(); return act('editItem', { name: id, fix });
      }
      case 'generate': {
        const r = await act('suggestText', { text: val('genText'), place: val('genPlace') }, { reload: false, quiet: true });
        if (r) $('genOut').innerHTML = r.price ? `<b class="price" style="font-size:26px">${money(r.price)}</b> · ${esc(r.cat)}${r.sub ? ' · ' + esc(r.sub) : ''} · ${esc(r.size)} · ${esc(r.quality)}${r.effect ? ' · ' + esc(r.effect) : ''}${r.hunger ? ' · hunger +' + r.hunger + '%' : ''}${r.thirst ? ' · thirst +' + r.thirst + '%' : ''} · ${tag(r.confidence)}` : `${tag('Needs review')} No keyword matched. Set it by hand in Items.`;
        return;
      }
      case 'suggestTaxes': return act('suggestTaxes', {});
      case 'suggestTaxesGrowth': return act('suggestTaxes', { useGrowth: true });
      case 'runWeeklyTax': return act('runWeeklyTax', {});
      case 'runBudget': return act('runBudget', {});
      case 'addDept': {
        const k = val('bAdd'); if (!k || document.querySelector(`[data-dept="${CSS.escape(k)}"]`)) return;
        $('bRows').insertAdjacentHTML('beforeend', `<tr data-dept="${esc(k)}"><td>${esc(k)}</td><td class="num"><input type="number" data-share value="0"></td><td class="num"><input type="number" data-fixed value="0" style="width:110px"></td><td class="num"><button class="sm ghost" data-act="rmDept">Remove</button></td></tr>`);
        return;
      }
      case 'rmDept': return b.closest('tr').remove();
      case 'budget': {
        const shares = {}, fixed = {};
        document.querySelectorAll('[data-dept]').forEach((tr) => { shares[tr.dataset.dept] = +tr.querySelector('[data-share]').value || 0; fixed[tr.dataset.dept] = +tr.querySelector('[data-fixed]').value || 0; });
        return act('budget', { budget: { mode: val('bMode'), shares, fixed, keepReserve: +val('bReserve'), payoutHour: +val('bHour') } });
      }
      case 'society': S.society = id; S.plan = null; return render();
      case 'addProduct': { const p = readPlan(); p.products.push({ label: '', sell: 0, cost: 0, perDay: 0 }); return render(); }
      case 'rmProduct': { const p = readPlan(); p.products.splice(+id, 1); return render(); }
      case 'savePlan': { const p = readPlan(); const r = await act('savePlan', { job: S.plan.job, plan: p }, { reload: false, quiet: true }); if (r && r.ok) { say('Plan saved.', 'ok'); S.plan = null; load(); } return; }
      case 'resetPlan': { await act('savePlan', { job: S.plan.job, plan: false }, { reload: false, quiet: true }); S.plan = null; return load(); }
      case 'report': { const r = await act('report', {}, { reload: false, quiet: true }); if (r) { S.data.report = r; render(); } return; }
      case 'restore': return act('restore', { version: +id });
      case 'undo': return act('undo', {});
      case 'settings': return act('settings', { applyShops: $('sShops').checked, sellBack: { pawn: +val('sPawn'), vehicle: +val('sVeh') }, starter: { cash: +val('sCash'), bank: +val('sBank') }, interval: +val('sInt') });
      case 'preview': return showPreview(false);
      case 'applyAsk': return showPreview(true);
      case 'apply': { const reason = val('reason'); closeModal(); const r = await act('apply', { reason }, { quiet: true }); if (r) say(r.message, r.ok ? 'ok' : 'err'); return; }
      case 'discard': await act('discard', {}, { quiet: true }); say('Staged changes thrown away.'); return;
      case 'export': return showExport();
      case 'copy': return copyText(id, b);
    }
  });

  document.addEventListener('change', (e) => {
    const t = e.target;
    if (t.dataset.tier) return act('tier', { job: t.dataset.tier, tier: t.value });
    if (t.dataset.exempt) return act('exempt', { job: t.dataset.exempt, on: t.checked });
    if (t.dataset.tax) return act('tax', { kind: t.dataset.tax, rate: +t.value });
    if (t.dataset.min !== undefined) return act('minutes', { id: t.dataset.min, minutes: t.value === '' ? null : +t.value });
    if (t.id === 'aJob' || t.id === 'aSrc') { // refresh the grade list for the picked job
      const j = arr(S.data.jobs).find((x) => x.job === $('aJob').value);
      if (j && $('aGrade')) $('aGrade').innerHTML = arr(j.grades).map((g) => `<option value="${g.level}">${esc(g.name)} (${money(g.current)})</option>`).join('');
      return;
    }
    if (t.closest('[data-plan],[data-grade],[data-prod]') && S.plan) {
      const p = readPlan();
      post('action', { action: 'calcPlan', payload: { plan: p } }).then((r) => { if (r && r.result) { S.plan.result = r.result; $('planOut').innerHTML = planResult(r.result); } });
    }
  });

  let searchTimer;
  document.addEventListener('input', (e) => {
    if (e.target.id !== 'search') return;
    clearTimeout(searchTimer);
    searchTimer = setTimeout(() => { S.search = e.target.value; render(); const el = $('search'); if (el) { el.focus(); el.setSelectionRange(el.value.length, el.value.length); } }, 250);
  });

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { if (!$('modal').classList.contains('hidden')) closeModal(); else post('close'); }
    if (e.key === 'Enter' && e.target.id === 'genText') document.querySelector('[data-act="generate"]').click();
  });

  // the panel is designed at 1280 x 800: scale it to the screen so it is never squished or tiny
  function fit() { const z = Math.max(0.6, Math.min(innerWidth * 0.94 / 1280, innerHeight * 0.92 / 800, 2.5)); $('app').style.zoom = z; }
  window.addEventListener('resize', fit);
  fit();

  window.addEventListener('message', (e) => {
    const m = e.data || {};
    if (m.action === 'open') { S.perm = m.perm; $('app').classList.remove('hidden'); say(''); load(S.tab || 'overview'); }
    if (m.action === 'close') { $('app').classList.add('hidden'); closeModal(); }
    if (m.action === 'refresh' && !$('app').classList.contains('hidden')) load();
  });
})();
