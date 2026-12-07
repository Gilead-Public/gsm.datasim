/* gsm Test Data Explorer: loads gsm.core test data objects from the explorer-data branch. */
(function () {
  "use strict";

  // The explorer-data branch is a history-less JSON copy of each data-* release's
  // objects, built by .github/workflows/explorer-data.yaml. raw.githubusercontent.com
  // allows cross-origin reads; release downloads don't.
  const DATA_URL = "https://raw.githubusercontent.com/Gilead-Public/gsm.datasim/explorer-data/";
  const PAGE_SIZE = 50;
  const LEVELS = ["site", "country", "study"];
  // Objects with country/study variants: `<base>`, `<base>_country`, `<base>_study`.
  const LEVELED = /^(reporting[A-Za-z]+)(?:_(country|study))?$/;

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

  const state = {
    releases: [], releaseCache: {}, lastTable: null, nav: 0,
    current: null, object: "overview", level: "site", dataset: null
  };

  function setStatus(msg, isError) {
    $("status").textContent = msg || "";
    $("status").className = isError ? "error" : "";
  }

  // ---- Data branch ------------------------------------------------------

  async function getJson(path) {
    let res;
    try {
      res = await fetch(DATA_URL + path);
    } catch (e) {
      throw new Error("Could not reach " + DATA_URL + path + " (" + e.message + ").");
    }
    if (!res.ok) throw new Error("Request failed (" + res.status + "): " + DATA_URL + path);
    return res.json();
  }

  async function listReleases() {
    const index = await getJson("releases.json");
    return (index.releases || [])
      .filter((r) => r.tag && r.tag.startsWith("data-"))
      .sort((a, b) => b.created.localeCompare(a.created));
  }

  async function loadRelease(tag) {
    if (state.releaseCache[tag]) return state.releaseCache[tag];
    const rel = state.releases.find((r) => r.tag === tag);
    if (!rel) throw new Error("Unknown release " + tag);
    setStatus("Loading " + tag + "...");
    const [snapshot, index] = await Promise.all([
      getJson(tag + "/snapshot.json"), getJson(tag + "/objects.json")
    ]);
    const out = { tag, release: rel, snapshot, objects: index.objects || {} };
    state.releaseCache[tag] = out;
    return out;
  }

  // Table files are column-oriented: {nrow, columns: [{name, type, values}]}.
  // Only the most recent table is kept, since some (Raw_LB) are ~40 MB of JSON.
  async function loadTable(tag, meta) {
    const key = tag + "/" + meta.file;
    if (state.lastTable && state.lastTable.key === key) return state.lastTable.table;
    state.lastTable = null;
    const big = meta.nrow * meta.ncol > 500000;
    setStatus("Loading " + meta.file + " (" + meta.nrow.toLocaleString() + " rows" +
      (big ? "; this one is large and may take a moment" : "") + ")...");
    const json = await getJson(key);
    const columns = json.columns.map((c) => c.name);
    const types = Object.fromEntries(json.columns.map((c) => [c.name, c.type]));
    const rows = new Array(json.nrow);
    for (let i = 0; i < json.nrow; i++) {
      const r = {};
      for (const c of json.columns) r[c.name] = c.values[i];
      rows[i] = r;
    }
    const out = { rows, columns, types };
    state.lastTable = { key, table: out };
    return out;
  }

  // ---- Object structure -------------------------------------------------

  // Entries for the Object menu: plain objects, `lSource`, and one entry per
  // leveled reporting object (its levels chosen with the Group Level menu).
  function objectMenu(data) {
    const seen = new Set();
    const out = [];
    Object.keys(data.objects).forEach((name) => {
      const m = name.match(LEVELED);
      const entry = m ? m[1] : name;
      if (!seen.has(entry)) { seen.add(entry); out.push(entry); }
    });
    return out;
  }

  function levelsFor(data, base) {
    return LEVELS.filter((l) => data.objects[l === "site" ? base : base + "_" + l]);
  }

  // The metadata ({nrow, ncol, file}) of the table currently selected, or null.
  function selectedMeta(data) {
    if (state.object === "overview") return null;
    const levels = levelsFor(data, state.object);
    if (levels.length && LEVELED.test(state.object)) {
      const name = state.level === "site" ? state.object : state.object + "_" + state.level;
      return Object.assign({ label: name }, data.objects[name]);
    }
    const obj = data.objects[state.object];
    if (!obj) return null;
    if (obj.type === "list") {
      const t = obj.tables[state.dataset];
      return t ? Object.assign({ label: state.object + "$" + state.dataset }, t) : null;
    }
    return Object.assign({ label: state.object }, obj);
  }

  // ---- Column summaries -------------------------------------------------

  function summarizeColumn(rows, col, type) {
    let missing = 0;
    const distinct = new Set();
    const examples = [];
    for (const r of rows) {
      const v = r[col];
      if (v === null || v === undefined || v === "") { missing++; continue; }
      if (distinct.size < 10001) distinct.add(v);
      if (examples.length < 3 && !examples.includes(v)) examples.push(v);
    }
    return {
      column: col, type: type || "-",
      missing: rows.length ? (100 * missing / rows.length).toFixed(1) + "%" : "-",
      distinct: distinct.size > 10000 ? ">10000" : distinct.size,
      examples: examples.join(", ")
    };
  }

  // ---- Rendering --------------------------------------------------------

  function kv(rows) {
    return el("table", { class: "meta" }, rows.map(([k, v]) => el("tr", {}, el("td", {}, k), el("td", {}, v))));
  }

  function renderOverview(data) {
    const s = data.snapshot;
    const pkgs = s.packages || {};
    const inventory = [];
    Object.entries(data.objects).forEach(([name, obj]) => {
      if (obj.type === "list") {
        Object.entries(obj.tables).forEach(([t, m]) => inventory.push([name + "$" + t, m]));
      } else {
        inventory.push([name, obj]);
      }
    });
    $("view").replaceChildren(
      el("h2", {}, data.tag),
      kv([
        ["Created", s.created || data.release.created],
        ["Fingerprint", (s.key || "").replace(/^sha256:/, "")],
        ["Release", el("a", { href: data.release.url, target: "_blank", rel: "noopener" }, data.release.url)],
        ["Download", el("a", { href: data.release.url.replace("/tag/", "/download/") + "/" + data.tag + ".zip" }, data.tag + ".zip")]
      ]),
      el("h3", {}, "Packages"),
      el("table", {},
        el("tr", {}, ["Package", "Version", "SHA"].map((h) => el("th", {}, h))),
        Object.keys(pkgs).sort().map((n) => el("tr", {},
          el("td", {}, n), el("td", {}, pkgs[n].version || "-"), el("td", {}, (pkgs[n].remote_sha || "-").slice(0, 10))))),
      el("h3", {}, "Objects"),
      el("table", {},
        el("tr", {}, ["Object", "Rows", "Columns"].map((h) => el("th", {}, h))),
        inventory.map(([name, m]) => el("tr", {},
          el("td", {}, name), el("td", {}, m.nrow.toLocaleString()), el("td", {}, m.ncol))))
    );
  }

  function renderTable(label, t) {
    const view = $("view");
    const ui = { tab: "data", sortCol: null, sortDir: 1, search: "", page: 0 };

    // Redraws replace the DOM, so remember which control had focus (by its
    // data-focus id) and the search caret, and restore them afterwards.
    function captureFocus() {
      const f = document.activeElement;
      if (!f || !view.contains(f) || !f.dataset || !f.dataset.focus) return null;
      return { id: f.dataset.focus, start: f.selectionStart, end: f.selectionEnd };
    }
    function restoreFocus(saved) {
      if (!saved) return;
      const target = Array.from(view.querySelectorAll("[data-focus]")).find((n) => n.dataset.focus === saved.id);
      if (!target) return;
      target.focus();
      if (target.type === "search" && saved.start !== null && saved.start !== undefined) {
        target.setSelectionRange(saved.start, saved.end);
      }
    }

    function draw() {
      const saved = captureFocus();
      const tab = (id, text) => el("button", {
        class: ui.tab === id ? "active" : "", "data-focus": "tab:" + id,
        onclick: () => { ui.tab = id; draw(); }
      }, text);
      const tabs = el("div", { class: "tabs" }, tab("data", "Data"), tab("schema", "Schema"));
      const header = [el("h2", {}, label), el("p", {}, t.rows.length.toLocaleString() + " rows x " + t.columns.length + " columns"), tabs];

      if (ui.tab === "schema") {
        const cols = ["column", "type", "missing", "distinct", "examples"];
        view.replaceChildren(...header, el("table", {},
          el("tr", {}, cols.map((c) => el("th", {}, c))),
          t.columns.map((c) => {
            const s = summarizeColumn(t.rows, c, t.types[c]);
            return el("tr", {}, cols.map((k) => el("td", {}, s[k])));
          })));
        restoreFocus(saved);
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
      const search = el("input", { type: "search", placeholder: "Search all columns", value: ui.search, "data-focus": "search" });
      search.oninput = () => { ui.search = search.value; ui.page = 0; draw(); };
      const controls = el("div", { class: "controls" }, search,
        el("button", { "data-focus": "prev", onclick: () => { if (ui.page > 0) { ui.page--; draw(); } } }, "Prev"),
        "Page " + (ui.page + 1) + " of " + pages + " (" + rows.length.toLocaleString() + " rows)",
        el("button", { "data-focus": "next", onclick: () => { if (ui.page < pages - 1) { ui.page++; draw(); } } }, "Next"));
      const sortHeader = (c) => {
        const active = ui.sortCol === c;
        const btn = el("button", { class: "sort", "data-focus": "sort:" + c, onclick: () => {
          ui.sortDir = active ? -ui.sortDir : 1; ui.sortCol = c; draw();
        } }, c + (active ? (ui.sortDir > 0 ? " \u25B2" : " \u25BC") : ""));
        return el("th", { "aria-sort": active ? (ui.sortDir > 0 ? "ascending" : "descending") : "none" }, btn);
      };
      view.replaceChildren(...header, controls, el("table", {},
        el("tr", {}, t.columns.map(sortHeader)),
        pageRows.map((r) => el("tr", {}, t.columns.map((c) => el("td", {}, fmt(r[c])))))));
      restoreFocus(saved);
    }
    draw();
  }

  function fmt(v) {
    if (v === null || v === undefined) return "";
    if (typeof v === "boolean") return v ? "TRUE" : "FALSE";
    return v;
  }

  // ---- Menus and navigation ---------------------------------------------

  function setOptions(select, values, selected) {
    select.replaceChildren(...values.map((v) => el("option", { value: v }, v)));
    select.value = selected;
  }

  function showMenu(id, visible) {
    $(id).closest("label").hidden = !visible;
  }

  function updateUrl() {
    const p = new URLSearchParams();
    p.set("release", state.current);
    p.set("object", state.object);
    if (!$("level").closest("label").hidden) p.set("level", state.level);
    if (!$("dataset").closest("label").hidden) p.set("dataset", state.dataset);
    history.replaceState(null, "", "?" + p.toString());
  }

  // Sync menus to state (falling back when a choice isn't available in this
  // release), then draw the view. `nav` identifies this navigation; a newer
  // one supersedes it.
  async function render(nav) {
    const data = state.releaseCache[state.current];
    const objects = objectMenu(data);
    if (state.object !== "overview" && !objects.includes(state.object)) state.object = "overview";
    setOptions($("object"), ["overview"].concat(objects), state.object);

    const levels = state.object !== "overview" && LEVELED.test(state.object) ? levelsFor(data, state.object) : [];
    showMenu("level", levels.length > 0);
    if (levels.length) {
      if (!levels.includes(state.level)) state.level = levels[0];
      setOptions($("level"), levels, state.level);
    }

    const obj = data.objects[state.object];
    const isList = obj && obj.type === "list";
    showMenu("dataset", isList);
    if (isList) {
      const names = Object.keys(obj.tables);
      if (!names.includes(state.dataset)) state.dataset = names[0];
      setOptions($("dataset"), names, state.dataset);
    }

    updateUrl();
    const meta = selectedMeta(data);
    if (!meta) { renderOverview(data); return; }
    $("view").replaceChildren();
    const table = await loadTable(state.current, meta);
    if (nav !== state.nav) return;
    setStatus("");
    renderTable(meta.label, table);
  }

  async function show() {
    const nav = ++state.nav;
    try {
      await loadRelease(state.current);
      // Ignore completions of navigations the user has since replaced.
      if (nav !== state.nav) return;
      setStatus("");
      await render(nav);
    } catch (e) {
      if (nav === state.nav) setStatus(e.message, true);
    }
  }

  async function init() {
    const params = new URLSearchParams(location.search);
    showMenu("level", false);
    showMenu("dataset", false);
    setStatus("Listing releases...");
    try {
      state.releases = await listReleases();
    } catch (e) {
      setStatus(e.message, true);
      return;
    }
    if (!state.releases.length) { setStatus("No data releases found.", true); return; }
    $("release").append(...state.releases.map((r) =>
      el("option", { value: r.tag }, r.tag + " (" + r.created.slice(0, 10) + ")")));
    const has = (t) => state.releases.some((r) => r.tag === t);
    state.current = has(params.get("release")) ? params.get("release") : state.releases[0].tag;
    state.object = params.get("object") || "overview";
    state.level = LEVELS.includes(params.get("level")) ? params.get("level") : "site";
    state.dataset = params.get("dataset");
    $("release").value = state.current;
    $("release").onchange = () => { state.current = $("release").value; show(); };
    $("object").onchange = () => { state.object = $("object").value; show(); };
    $("level").onchange = () => { state.level = $("level").value; show(); };
    $("dataset").onchange = () => { state.dataset = $("dataset").value; show(); };
    show();
  }

  init();
})();
