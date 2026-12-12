{% assign dec_pages = site.pages | where_exp: "p", "p.dir == '/docs/decisions/'" %}{% assign dec = dec_pages.size | minus: 1 %}
<div class="hero">
<span class="eyebrow">Offline-first · iOS + Android · Swift + Skip</span>
<h1>Run the whole shop from one pocket-sized app.</h1>
<p>Apoorva is a POS and business manager for small shops. Billing, stock, dues and cashflow work with no network. SQLite on the device is the source of truth, and Firestore syncs in the background.</p>
<div class="cta"><a href="docs/01-product-vision-and-features.html">Read the vision</a><a class="ghost" href="designs/">Browse 140 screens</a><a class="ghost" href="docs/12-firestore-data-model.html">Firebase schema</a></div>
</div>

<div class="stats">
<div class="stat"><b data-count="12">0</b><span>planning docs</span></div>
<div class="stat"><b data-count="140">0</b><span>designed screens, light + dark</span></div>
<div class="stat"><b data-count="4">0</b><span>shop verticals with tailored billing</span></div>
<div class="stat"><b data-count="{{ dec }}">0</b><span>recorded decisions</span></div>
</div>

<h2 class="section-h">Jump in</h2>
<p class="section-sub">Pick the question you came with. Press <kbd>⌘K</kbd> or <kbd>/</kbd> anywhere to search everything.</p>

<div class="cards">
  <a class="card" href="docs/01-product-vision-and-features.html"><div class="ico">🧭</div><strong>Product vision</strong><span>Personas, modules, MVP vs later</span></a>
  <a class="card" href="docs/02-requirements.html"><div class="ico">📋</div><strong>Requirements</strong><span>Filterable FR table, each mapped to its implementation</span></a>
  <a class="card" href="docs/03-architecture-hld.html"><div class="ico">🏗️</div><strong>Architecture</strong><span>Layers, module graph, sync, ERD</span></a>
  <a class="card" href="docs/04-ui-design.html"><div class="ico">🎨</div><strong>UI design</strong><span>Themes, navigation, screen index</span></a>
  <a class="card" href="designs/"><div class="ico">📱</div><strong>Screen gallery</strong><span>Searchable thumbnails with full-size zoom</span></a>
  <a class="card" href="docs/12-firestore-data-model.html"><div class="ico">🗄️</div><strong>Firebase schema</strong><span>Collections, documents, enums, sync queries</span></a>
  <a class="card" href="docs/09-roadmap-and-risks.html"><div class="ico">🗺️</div><strong>Roadmap and risks</strong><span>Milestone timeline and a risk heatmap</span></a>
  <a class="card" href="docs/decisions/"><div class="ico">🧾</div><strong>Decisions log</strong><span>Findings and decisions per topic</span></a>
</div>

<h2 class="section-h">How the app is layered</h2>
<p class="section-sub">Each layer only depends on the ones below it. Hover to see what lives where.</p>

<div class="stack">
  <div class="layer" style="--c:#ec4899"><b>Apoorva (app)</b><span>Skip app shell for iOS and Android</span></div>
  <div class="layer" style="--c:#a855f7"><b>ApoorvaAppCore</b><span>Composition root, router, home. Wires every dependency, no singletons</span></div>
  <div class="layer" style="--c:#6366f1"><b>ApoorvaModules</b><span>Feature screens and view models: POS, Cashflow, Inventory, Customers, Sale, Profile</span></div>
  <div class="layer" style="--c:#0ea5e9"><b>ApoorvaRepository</b><span>Offline-first coordination between local storage and services</span></div>
  <div class="layer" style="--c:#14b8a6"><b>Storage · Services · Flags</b><span>SQLite DAOs, Firebase Auth and Firestore, Remote Config feature flags</span></div>
  <div class="layer" style="--c:#22c55e"><b>Models · Utilities</b><span>Pure Codable data models and foundation helpers</span></div>
</div>

<h2 class="section-h">Offline first, sync later</h2>
<p class="section-sub">A bill is saved on the device first. The cloud catches up whenever there is a connection.</p>

<div class="flow">
  <div class="node">Shop screen<small>bill, stock, cash</small></div><div class="wire"></div>
  <div class="node">SQLite<small>source of truth</small></div><div class="wire"></div>
  <div class="node">Outbox<small>queued changes</small></div><div class="wire"></div>
  <div class="node">Firestore<small>background sync</small></div>
</div>

See the [full docs index](docs/README.md) for all twelve documents.
