/* gsm Test Data Explorer: loads data-* releases live from the GitHub API. */
(function () {
  "use strict";

  const REPO = "Gilead-Public/gsm.datasim";
  const API = "https://api.github.com/repos/" + REPO;
  const PAGE_SIZE = 50;

  const $ = (id) => document.getElementById(id);
  const el = (tag, attrs, ...kids) => {
    const node = document.createElement(tag);
    Object.entries(attrs || {}).forEach(([k, v]) => {
      if (k === "onclick") node.onclick = v;
      else if (k === "class") node.className = v;
      else node.setAttribute(k, v);
    });
    kids.flat().forEach((k) => node.append(k instanceof Node ? k : String(k ?? "")));
    return node;
  };

  const state = { releases: [], loaded: {}, current: null, compare: null, table: null };

  function setStatus(msg, isError) {
    $("status").textContent = msg || "";
    $("status").className = isError ? "error" : "";
  }

  // ---- GitHub API -------------------------------------------------------

  async function apiFetch(url, accept) {
    const res = await fetch(url, { headers: { Accept: accept || "application/vnd.github+json" } });
    if (!res.ok) {
      const remaining = res.headers.get("x-ratelimit-remaining");
      if ((res.status === 403 || res.status === 429) && remaining === "0") {
        const reset = new Date(Number(res.headers.get("x-ratelimit-reset")) * 1000);
        throw new Error("GitHub API rate limit reached (60 requests/hour). Try again after " +
          reset.toLocaleTimeString() + ".");
      }
      throw new Error("GitHub request failed (" + res.status + "): " + url);
    }
    return res;
  }

  async function listReleases() {
    const cached = sessionStorage.getItem("tde-releases");
    if (cached) return JSON.parse(cached);
    const out = [];
    for (let page = 1; page < 20; page++) {
      const res = await apiFetch(API + "/releases?per_page=100&page=" + page);
      const batch = await res.json();
      out.push(...batch);
      if (batch.length < 100) break;
    }
    const releases = out
      .filter((r) => r.tag_name.startsWith("data-"))
      .map((r) => {
        const zip = r.assets.find((a) => a.name === r.tag_name + ".zip");
        return {
          tag: r.tag_name, created: r.created_at, url: r.html_url,
          zipId: zip && zip.id, zipSize: zip && zip.size
        };
      })
      .filter((r) => r.zipId)
      .sort((a, b) => b.created.localeCompare(a.created));
    sessionStorage.setItem("tde-releases", JSON.stringify(releases));
    return releases;
  }

  // ---- IndexedDB cache (releases are immutable) ------------------------

  function idb() {
    return new Promise((resolve) => {
      if (!window.indexedDB) return resolve(null);
      const req = indexedDB.open("gsm-testdata-explorer", 1);
      req.onupgradeneeded = () => req.result.createObjectStore("zips");
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => resolve(null);
    });
  }
  async function cacheGet(key) {
    const db = await idb();
    if (!db) return null;
    return new Promise((resolve) => {
      const req = db.transaction("zips").objectStore("zips").get(key);
      req.onsuccess = () => resolve(req.result || null);
      req.onerror = () => resolve(null);
    });
  }
  async function cachePut(key, value) {
    const db = await idb();
    if (!db) return;
    try { db.transaction("zips", "readwrite").objectStore("zips").put(value, key); } catch (e) { /* quota */ }
  }

  // ---- Release loading ---------------------------------------------------

  async function loadRelease(tag) {
    if (state.loaded[tag]) return state.loaded[tag];
    const rel = state.releases.find((r) => r.tag === tag);
    if (!rel) throw new Error("Unknown release " + tag);
    let buf = await cacheGet(tag);
    if (!buf) {
      setStatus("Downloading " + tag + " (" + (rel.zipSize / 1e6).toFixed(1) + " MB)...");
      const res = await apiFetch(API + "/releases/assets/" + rel.zipId, "application/octet-stream");
      buf = await res.arrayBuffer();
      cachePut(tag, buf);
    }
    setStatus("Reading " + tag + "...");
    const files = fflate.unzipSync(new Uint8Array(buf));
    const dec = new TextDecoder("utf-8");
    const snapshot = files["snapshot.json"] ? JSON.parse(dec.decode(files["snapshot.json"])) : {};
    const tables = {};
    Object.keys(files).filter((f) => f.endsWith(".csv")).sort().forEach((f) => {
      const parsed = Papa.parse(dec.decode(files[f]), {
        header: true, dynamicTyping: true, skipEmptyLines: true
      });
      tables[f.replace(/\.csv$/, "")] = { rows: parsed.data, columns: parsed.meta.fields || [] };
    });
    const out = { tag, release: rel, snapshot, tables };
    state.loaded[tag] = out;
    return out;
  }

  // ---- Classification ---------------------------------------------------

  function classify(name) {
    const level = name.endsWith("_country") ? "Country" : name.endsWith("_study") ? "Study" : "Site";
    const kind = name.startsWith("analytics") ? "Analytics" : "Reporting";
    return { level, kind };
  }

  // ---- Column summaries -------------------------------------------------

  function summarizeColumn(rows, col) {
    let missing = 0, nNum = 0, nBool = 0;
    const distinct = new Set();
    const examples = [];
    for (const r of rows) {
      const v = r[col];
      if (v === null || v === undefined || v === "" || v === "NA") { missing++; continue; }
      if (typeof v === "number") nNum++;
      else if (typeof v === "boolean") nBool++;
      if (distinct.size < 10001) distinct.add(v);
      if (examples.length < 3 && !examples.includes(v)) examples.push(v);
    }
    const present = rows.length - missing;
    let type = "character";
    if (present === 0) type = "empty";
    else if (nNum === present) type = "numeric";
    else if (nBool === present) type = "logical";
    else if (examples.every((e) => /^\d{4}-\d{2}-\d{2}/.test(String(e)))) type = "date";
    return {
      column: col, type,
      missing: rows.length ? (100 * missing / rows.length).toFixed(1) + "%" : "-",
      distinct: distinct.size > 10000 ? ">10000" : distinct.size,
      examples: examples.join(", ")
    };
  }

  // ---- Rendering --------------------------------------------------------

  function renderTree() {
    const data = state.loaded[state.current];
    const tree = $("tree");
    tree.replaceChildren();
    tree.append(el("button", { class: state.table === null ? "active" : "", onclick: () => selectTable(null) },
      state.compare ? "Overview & comparison" : "Overview"));
    const groups = {};
    Object.keys(data.tables).forEach((name) => {
      const { level, kind } = classify(name);
      const key = level + " / " + kind;
      (groups[key] = groups[key] || []).push(name);
    });
    ["Site / Reporting", "Site / Analytics", "Country / Reporting", "Country / Analytics",
      "Study / Reporting"].concat(Object.keys(groups)).filter((k, i, a) => groups[k] && a.indexOf(k) === i)
      .forEach((key) => {
        tree.append(el("h3", {}, key));
        groups[key].forEach((name) => {
          const t = data.tables[name];
          tree.append(el("button", { class: state.table === name ? "active" : "", onclick: () => selectTable(name) },
            name, " ", el("small", {}, t.rows.length.toLocaleString() + " x " + t.columns.length)));
        });
      });
  }

  function kv(rows) {
    return el("table", { class: "meta" }, rows.map(([k, v]) => el("tr", {}, el("td", {}, k), el("td", {}, v))));
  }

  function packageTable(snapA, snapB) {
    const pa = snapA.packages || {}, pb = (snapB && snapB.packages) || null;
    const names = Array.from(new Set(Object.keys(pa).concat(pb ? Object.keys(pb) : []))).sort();
    const head = ["Package", "Version", "SHA"].concat(pb ? ["Compare version", "Compare SHA"] : []);
    return el("table", {},
      el("tr", {}, head.map((h) => el("th", {}, h))),
      names.map((n) => {
        const a = pa[n] || {}, b = pb ? pb[n] || {} : null;
        const changed = b && (a.version !== b.version || a.remote_sha !== b.remote_sha);
        return el("tr", { class: changed ? "added" : "" },
          el("td", {}, n), el("td", {}, a.version || "-"), el("td", {}, (a.remote_sha || "-").slice(0, 10)),
          b ? [el("td", {}, b.version || "-"), el("td", {}, (b.remote_sha || "-").slice(0, 10))] : []);
      }));
  }

  function metricIds(data) {
    const ids = new Set();
    Object.keys(data.tables).filter((n) => n.startsWith("reportingMetrics")).forEach((n) =>
      data.tables[n].rows.forEach((r) => r.MetricID && ids.add(r.MetricID)));
    return ids;
  }

  function comparison(a, b) {
    const names = Array.from(new Set(Object.keys(a.tables).concat(Object.keys(b.tables)))).sort();
    const rows = names.map((n) => {
      const ta = a.tables[n], tb = b.tables[n];
      if (!ta) return el("tr", { class: "removed" }, el("td", {}, n), el("td", { colspan: 4 }, "only in " + b.tag));
      if (!tb) return el("tr", { class: "added" }, el("td", {}, n), el("td", { colspan: 4 }, "only in " + a.tag));
      const added = ta.columns.filter((c) => !tb.columns.includes(c));
      const removed = tb.columns.filter((c) => !ta.columns.includes(c));
      const delta = ta.rows.length - tb.rows.length;
      return el("tr", {},
        el("td", {}, n),
        el("td", {}, ta.rows.length.toLocaleString()),
        el("td", { class: delta > 0 ? "added" : delta < 0 ? "removed" : "" }, delta === 0 ? "" : (delta > 0 ? "+" : "") + delta),
        el("td", { class: "added" }, added.join(", ")),
        el("td", { class: "removed" }, removed.join(", ")));
    });
    const ma = metricIds(a), mb = metricIds(b);
    const mAdded = [...ma].filter((m) => !mb.has(m)).sort();
    const mRemoved = [...mb].filter((m) => !ma.has(m)).sort();
    return [
      el("h3", {}, "Tables (" + a.tag + " vs " + b.tag + ")"),
      el("table", {},
        el("tr", {}, ["Table", "Rows", "Row change", "Columns added", "Columns removed"].map((h) => el("th", {}, h))),
        rows),
      el("h3", {}, "Metrics"),
      kv([["Added", el("span", { class: "added" }, mAdded.join(", ") || "none")],
        ["Removed", el("span", { class: "removed" }, mRemoved.join(", ") || "none")]])
    ];
  }

  function renderOverview() {
    const data = state.loaded[state.current];
    const cmp = state.compare && state.loaded[state.compare];
    const s = data.snapshot;
    const view = $("view");
    view.replaceChildren(
      el("h2", {}, data.tag),
      kv([
        ["Created", s.created || data.release.created],
        ["Fingerprint", (s.key || "").replace(/^sha256:/, "")],
        ["Release", el("a", { href: data.release.url, target: "_blank", rel: "noopener" }, data.release.url)],
        ["Download", el("a", { href: data.release.url.replace("/tag/", "/download/") + "/" + data.tag + ".zip" }, data.tag + ".zip")]
      ]),
      el("h3", {}, "Packages"),
      packageTable(s, cmp && cmp.snapshot),
      cmp ? comparison(data, cmp) : []
    );
  }

  function renderTable(name) {
    const t = state.loaded[state.current].tables[name];
    const view = $("view");
    const ui = { tab: "data", sortCol: null, sortDir: 1, search: "", page: 0 };

    function draw() {
      const tabs = el("div", { class: "tabs" },
        el("button", { class: ui.tab === "data" ? "active" : "", onclick: () => { ui.tab = "data"; draw(); } }, "Data"),
        el("button", { class: ui.tab === "schema" ? "active" : "", onclick: () => { ui.tab = "schema"; draw(); } }, "Schema"));
      const header = [el("h2", {}, name), el("p", {}, t.rows.length.toLocaleString() + " rows x " + t.columns.length + " columns"), tabs];

      if (ui.tab === "schema") {
        const cols = ["column", "type", "missing", "distinct", "examples"];
        view.replaceChildren(...header, el("table", {},
          el("tr", {}, cols.map((c) => el("th", {}, c))),
          t.columns.map((c) => { const s = summarizeColumn(t.rows, c); return el("tr", {}, cols.map((k) => el("td", {}, s[k]))); })));
        return;
      }

      let rows = t.rows;
      if (ui.search) {
        const q = ui.search.toLowerCase();
        rows = rows.filter((r) => t.columns.some((c) => String(r[c] ?? "").toLowerCase().includes(q)));
      }
      if (ui.sortCol) {
        const c = ui.sortCol, d = ui.sortDir;
        rows = rows.slice().sort((x, y) => {
          const a = x[c], b = y[c];
          if (a === b) return 0;
          if (a === null || a === undefined) return 1;
          if (b === null || b === undefined) return -1;
          return (a < b ? -1 : 1) * d;
        });
      }
      const pages = Math.max(1, Math.ceil(rows.length / PAGE_SIZE));
      ui.page = Math.min(ui.page, pages - 1);
      const pageRows = rows.slice(ui.page * PAGE_SIZE, (ui.page + 1) * PAGE_SIZE);
      const search = el("input", { type: "search", placeholder: "Search all columns", value: ui.search });
      search.oninput = () => { ui.search = search.value; ui.page = 0; draw(); search.focus(); };
      const controls = el("div", { class: "controls" }, search,
        el("button", { onclick: () => { if (ui.page > 0) { ui.page--; draw(); } } }, "Prev"),
        "Page " + (ui.page + 1) + " of " + pages + " (" + rows.length.toLocaleString() + " rows)",
        el("button", { onclick: () => { if (ui.page < pages - 1) { ui.page++; draw(); } } }, "Next"));
      view.replaceChildren(...header, controls, el("table", {},
        el("tr", {}, t.columns.map((c) => el("th", {
          onclick: () => { ui.sortDir = ui.sortCol === c ? -ui.sortDir : 1; ui.sortCol = c; draw(); }
        }, c + (ui.sortCol === c ? (ui.sortDir > 0 ? " \u25B2" : " \u25BC") : "")))),
        pageRows.map((r) => el("tr", {}, t.columns.map((c) => el("td", {}, r[c] ?? ""))))));
      const s = view.querySelector("input[type=search]");
      if (document.activeElement !== s && ui.search) s.focus();
    }
    draw();
  }

  // ---- Navigation -------------------------------------------------------

  function updateUrl() {
    const p = new URLSearchParams();
    if (state.current) p.set("release", state.current);
    if (state.compare) p.set("compare", state.compare);
    if (state.table) p.set("table", state.table);
    history.replaceState(null, "", "?" + p.toString());
  }

  function selectTable(name) {
    state.table = name;
    updateUrl();
    renderTree();
    if (name && state.loaded[state.current].tables[name]) renderTable(name);
    else renderOverview();
  }

  async function show() {
    try {
      await loadRelease(state.current);
      if (state.compare) await loadRelease(state.compare);
      setStatus("");
      if (state.table && !state.loaded[state.current].tables[state.table]) state.table = null;
      selectTable(state.table);
    } catch (e) {
      setStatus(e.message, true);
    }
  }

  async function init() {
    const params = new URLSearchParams(location.search);
    setStatus("Listing releases...");
    try {
      state.releases = await listReleases();
    } catch (e) {
      setStatus(e.message, true);
      return;
    }
    if (!state.releases.length) { setStatus("No data releases found.", true); return; }
    const opt = (r) => el("option", { value: r.tag }, r.tag + " (" + r.created.slice(0, 10) + ")");
    $("release").append(...state.releases.map(opt));
    $("compare").append(...state.releases.map(opt));
    const has = (t) => state.releases.some((r) => r.tag === t);
    state.current = has(params.get("release")) ? params.get("release") : state.releases[0].tag;
    state.compare = has(params.get("compare")) ? params.get("compare") : null;
    state.table = params.get("table");
    $("release").value = state.current;
    $("compare").value = state.compare || "";
    $("release").onchange = () => { state.current = $("release").value; show(); };
    $("compare").onchange = () => { state.compare = $("compare").value || null; state.table = null; show(); };
    show();
  }

  init();
})();
