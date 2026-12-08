/* gsm Test Data Explorer: loads gsm.core test data objects from the explorer-data branch. */
(function () {
  "use strict";

  // The explorer-data branch is a history-less JSON copy of each data-* release's
  // objects, built by .github/workflows/explorer-data.yaml. raw.githubusercontent.com
  // allows cross-origin reads; release downloads don't.
  const DATA_URL = "https://raw.githubusercontent.com/Gilead-Public/gsm.datasim/explorer-data/";
  // The data-index branch records every bundle build with the gsm.datasim branch
  // it ran on (`source`); one bundle can be built from several branches.
  const INDEX_URL = "https://raw.githubusercontent.com/Gilead-Public/gsm.datasim/data-index/index.json";
  const BRANCHES = ["both", "main", "dev"];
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
    releases: [], sources: null, branch: "both", releaseCache: {}, lastTable: null, nav: 0,
    current: null, compare: null, object: "overview", level: "site", dataset: null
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

  // Map each tag to the gsm.datasim branches it was built from, or null if the
  // index can't be read (then nothing is filtered).
  async function loadSources() {
    try {
      const res = await fetch(INDEX_URL);
      if (!res.ok) return null;
      const out = {};
      ((await res.json()).builds || []).forEach((b) => {
        (out[b.tag] = out[b.tag] || new Set()).add(b.source);
      });
      return out;
    } catch (e) {
      return null;
    }
  }

  // Releases for the branch menu. Bundles built only from other branches (old
  // experimental builds) or missing from the index are never listed.
  function branchReleases() {
    if (!state.sources) return state.releases;
    const want = state.branch === "both" ? ["main", "dev"] : [state.branch];
    return state.releases.filter((r) => want.some((b) => state.sources[r.tag] && state.sources[r.tag].has(b)));
  }

  function fillReleaseMenu() {
    const label = (r) => r.tag + " (" + r.created.slice(0, 10) + ")";
    const list = branchReleases();
    $("release").replaceChildren(...list.map((r) => el("option", { value: r.tag }, label(r))));
    if (!list.some((r) => r.tag === state.current)) state.current = list.length ? list[0].tag : null;
    $("release").value = state.current;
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

  // NA (JSON null) and "" are counted separately: they mean different things in R.
  function summarizeColumn(rows, col, type) {
    let na = 0, empty = 0;
    const distinct = new Set();
    const examples = [];
    for (const r of rows) {
      const v = r[col];
      if (v === null || v === undefined) { na++; continue; }
      if (v === "") empty++;
      if (distinct.size < 10001) distinct.add(v);
      if (v !== "" && examples.length < 3 && !examples.includes(v)) examples.push(v);
    }
    const pct = (n) => rows.length ? (100 * n / rows.length).toFixed(1) + "%" : "-";
    return {
      column: col, type: type || "-",
      na: pct(na), empty: pct(empty),
      distinct: distinct.size > 10000 ? ">10000" : distinct.size,
      examples: examples.join(", ")
    };
  }

  // ---- Rendering --------------------------------------------------------

  function kv(rows) {
    return el("table", { class: "meta" }, rows.map(([k, v]) => el("tr", {}, el("td", {}, k), el("td", {}, v))));
  }

  // Every table in a release, keyed by display name (`lSource$Raw_AE`, `reportingResults_country`).
  function inventory(data) {
    const out = {};
    Object.entries(data.objects).forEach(([name, obj]) => {
      if (obj.type === "list") {
        Object.entries(obj.tables).forEach(([t, m]) => { out[name + "$" + t] = m; });
      } else {
        out[name] = obj;
      }
    });
    return out;
  }

  function signed(n) {
    if (n === null) return el("span", { class: "na" }, "-");
    if (n === 0) return "0";
    return el("span", { class: n > 0 ? "added" : "removed" }, (n > 0 ? "+" : "") + n.toLocaleString());
  }

  function objectsTable(data, cmp) {
    const cur = inventory(data);
    const old = cmp ? inventory(cmp) : {};
    const names = Object.keys(cur).concat(Object.keys(old).filter((n) => !(n in cur)));
    const head = ["Object", "Rows", "Columns"].concat(cmp ? ["\u0394 rows", "\u0394 columns", "Columns added", "Columns removed"] : []);
    const num = (v) => el("td", { class: "num" }, v);
    const rows = names.map((n) => {
      const m = cur[n], o = old[n];
      const cells = [el("td", {}, n),
        num(m ? m.nrow.toLocaleString() : el("span", { class: "na" }, "-")),
        num(m ? m.ncol : el("span", { class: "na" }, "-"))];
      if (cmp) {
        if (!o) {
          cells.push(el("td", { colspan: 4, class: "added" }, "new in " + data.tag));
        } else if (!m) {
          cells.push(el("td", { colspan: 4, class: "removed" }, "only in " + cmp.tag));
        } else {
          const mc = m.columns, oc = o.columns;
          const known = Array.isArray(mc) && Array.isArray(oc);
          cells.push(num(signed(m.nrow - o.nrow)), num(signed(m.ncol - o.ncol)),
            el("td", { class: "added cols" }, known ? mc.filter((c) => !oc.includes(c)).join(", ") : "?"),
            el("td", { class: "removed cols" }, known ? oc.filter((c) => !mc.includes(c)).join(", ") : "?"));
        }
      }
      return el("tr", { "data-name": n.toLowerCase() }, cells);
    });
    const body = el("tbody", {}, rows);
    // Filtering hides rows instead of redrawing, so the search box keeps focus.
    const search = el("input", { type: "search", placeholder: "Filter objects" });
    search.oninput = () => {
      const q = search.value.toLowerCase();
      rows.forEach((r) => { r.hidden = !!q && !r.dataset.name.includes(q); });
    };
    return [el("div", { class: "controls" }, search),
      el("table", {}, el("thead", {}, el("tr", {}, head.map((h, i) => el("th", { class: i > 0 && i < 5 ? "num" : "" }, h)))), body)];
  }

  function renderOverview(data) {
    const s = data.snapshot;
    const pkgs = s.packages || {};
    const cmp = state.compare && state.releaseCache[state.compare];
    // The compare select is rebuilt on every redraw; keep keyboard focus on it.
    const refocus = document.activeElement && document.activeElement.id === "compare";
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
      el("div", { class: "objects-head" }, el("h3", {}, "Objects"), compareMenu(data.tag)),
      ...objectsTable(data, cmp)
    );
    if (refocus) $("compare").focus();
  }

  // "Compare to" menu for the Overview: every release except the one shown.
  function compareMenu(current) {
    const sel = el("select", { id: "compare" }, el("option", { value: "" }, ""),
      ...branchReleases().filter((r) => r.tag !== current)
        .map((r) => el("option", { value: r.tag }, r.tag + " (" + r.created.slice(0, 10) + ")")));
    sel.value = state.compare || "";
    sel.onchange = () => { state.compare = sel.value || null; show(); };
    return el("label", {}, "Compare to ", sel);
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
        class: ui.tab === id ? "active" : "", "aria-pressed": String(ui.tab === id), "data-focus": "tab:" + id,
        onclick: () => { ui.tab = id; draw(); }
      }, text);
      const tabs = el("div", { class: "tabs", role: "group", "aria-label": "View" }, tab("data", "Data"), tab("schema", "Schema"));
      const header = [el("h2", {}, label), el("p", {}, t.rows.length.toLocaleString() + " rows x " + t.columns.length + " columns"), tabs];

      if (ui.tab === "schema") {
        const cols = ["column", "type", "na", "empty", "distinct", "examples"];
        const heads = { na: "NA", empty: "\"\" (empty)" };
        view.replaceChildren(...header, el("table", {},
          el("tr", {}, cols.map((c) => el("th", { class: c === "na" || c === "empty" || c === "distinct" ? "num" : "" }, heads[c] || c))),
          t.columns.map((c) => {
            const s = summarizeColumn(t.rows, c, t.types[c]);
            return el("tr", {}, cols.map((k) => el("td", { class: k === "na" || k === "empty" || k === "distinct" ? "num" : "" }, s[k])));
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

  // NA (JSON null) shows as a greyed "NA", distinct from an empty string.
  function fmt(v) {
    if (v === null || v === undefined) return el("span", { class: "na" }, "NA");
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
    if (state.branch !== "both") p.set("branch", state.branch);
    p.set("release", state.current);
    if (state.compare) p.set("compare", state.compare);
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
    if (!state.current) {
      $("view").replaceChildren();
      setStatus("No data releases found for " + state.branch + ".", true);
      return;
    }
    try {
      if (state.compare === state.current) state.compare = null;
      await Promise.all([loadRelease(state.current)].concat(state.compare ? [loadRelease(state.compare)] : []));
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
      [state.releases, state.sources] = await Promise.all([listReleases(), loadSources()]);
    } catch (e) {
      setStatus(e.message, true);
      return;
    }
    if (!state.releases.length) { setStatus("No data releases found.", true); return; }
    if (!state.sources) setStatus("Could not read the build index; showing every release.", true);
    showMenu("branch", !!state.sources);
    $("branch").append(...BRANCHES.map((b) => el("option", { value: b }, b)));
    state.branch = BRANCHES.includes(params.get("branch")) ? params.get("branch") : "both";
    $("branch").value = state.branch;
    state.current = params.get("release");
    fillReleaseMenu();
    if (!state.current) { setStatus("No data releases found for " + state.branch + ".", true); return; }
    const has = (t) => branchReleases().some((r) => r.tag === t);
    state.compare = has(params.get("compare")) ? params.get("compare") : null;
    state.object = params.get("object") || "overview";
    state.level = LEVELS.includes(params.get("level")) ? params.get("level") : "site";
    state.dataset = params.get("dataset");
    $("branch").onchange = () => {
      state.branch = $("branch").value;
      fillReleaseMenu();
      if (state.compare && !branchReleases().some((r) => r.tag === state.compare)) state.compare = null;
      show();
    };
    $("release").onchange = () => { state.current = $("release").value; show(); };
    $("object").onchange = () => { state.object = $("object").value; show(); };
    $("level").onchange = () => { state.level = $("level").value; show(); };
    $("dataset").onchange = () => { state.dataset = $("dataset").value; show(); };
    show();
  }

  init();
})();
