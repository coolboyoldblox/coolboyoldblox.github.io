#!/usr/bin/env bash
# One-click: create Kordot revival frontend + backend files, commit to a branch, push, and open a PR (if gh CLI present).
# Usage:
#   1. Save this file to your repo root as create_kordot.sh
#   2. Make executable: chmod +x create_kordot.sh
#   3. Run: ./create_kordot.sh
#
# WARNING: This script will create files and may overwrite files with the same paths.
# Run from your local repository root. Ensure 'git' is configured and you have push access.
# If you want to preview files first, extract the script content and inspect the here-doc blocks.
set -euo pipefail

BRANCH="feat/kordot-full"
COMMIT_MSG="Add Kordot Revival frontend and backend (demo)"
REMOTE_NAME="${REMOTE_NAME:-origin}"
PR_TITLE="Add Kordot Revival frontend & backend (demo)"
PR_BODY="This PR adds the Kordot Revival static frontend and demo Node/Express backend (SQLite). Review before merging.\n\nBackend: backend/\nFrontend: index.html, assets/\nDeployment helpers: render.yaml, .github/workflows/docker-deploy.yml"

confirm() {
  read -r -p "$1 [y/N] " resp
  case "$resp" in
    [yY][eE][sS]|[yY]) return 0 ;;
    *) return 1 ;;
  esac
}

echo "This will create many files (frontend + backend) in the current directory."
echo "Git branch to create: $BRANCH"
if ! confirm "Proceed and create files?"; then
  echo "Aborted."
  exit 1
fi

# Ensure inside a git repo
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Error: not inside a git repository. Run this from your repo root." >&2
  exit 1
fi

# Create directories
mkdir -p assets backend backend/routes backend/middleware .github/workflows

# ------------- FRONTEND FILES -------------
cat > assets/styles.css <<'EOF'
/* Shared Kordot revival styles */
:root{
  --brand:#0074BD;
  --accent:#00843D;
  --bg:#e3e3e3;
  --card:#ffffff;
  --muted:#666;
  --text:#111;
  --max-width:1100px;
  font-family: "Segoe UI", Tahoma, Geneva, Verdana, sans-serif;
}

html,body{height:100%;margin:0;background:var(--bg);color:var(--text);font-size:15px}
header{background:var(--brand);color:#fff;padding:10px 20px;display:flex;align-items:center;justify-content:space-between}
.logo{font-weight:bold;text-transform:uppercase}
nav a{color:#fff;text-decoration:none;margin:0 12px}
.wrap{max-width:var(--max-width);margin:28px auto;padding:0 20px}
.card{background:var(--card);padding:14px;border:1px solid #e6e6e6;border-radius:4px;margin-bottom:12px}
.btn{background:var(--accent);color:#fff;padding:8px 12px;border-radius:4px;text-decoration:none;font-weight:700}
.muted{color:var(--muted)}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:16px}
.nav-user{color:#fff;font-weight:600}
.small{font-size:13px;color:var(--muted)}
.footer{max-width:var(--max-width);margin:26px auto;text-align:center;color:var(--muted);font-size:12px;padding-bottom:20px}
@media (max-width:520px){ .wrap{margin:18px}}
EOF

cat > assets/app.js <<'EOF'
// Lightweight client helper for auth + API calls
// Usage: include <script src="/assets/app.js"></script> in pages
const KORDOT = (function(){
  const API_BASE = (window.__API_BASE__ || (location.origin.replace(location.port, '') + (location.port ? ':' + location.port : '') )) + '/api';
  // store in localStorage under 'kordot_token', 'kordot_user'
  function setToken(token){ localStorage.setItem('kordot_token', token); }
  function getToken(){ return localStorage.getItem('kordot_token'); }
  function setUser(user){ localStorage.setItem('kordot_user', JSON.stringify(user)); }
  function getUser(){ const s = localStorage.getItem('kordot_user'); return s ? JSON.parse(s) : null; }
  function logout(){ localStorage.removeItem('kordot_token'); localStorage.removeItem('kordot_user'); location.reload(); }

  async function fetchJSON(path, opts = {}) {
    const headers = opts.headers || {};
    headers['Content-Type'] = 'application/json';
    const token = getToken();
    if (token) headers['Authorization'] = 'Bearer ' + token;
    const res = await fetch(API_BASE + path, { ...opts, headers });
    if (!res.ok) {
      const txt = await res.text().catch(()=>null);
      let json;
      try{ json = JSON.parse(txt); }catch(e){ json = { error: txt || res.statusText }; }
      throw { status: res.status, body: json };
    }
    return res.json().catch(()=>null);
  }

  async function login(usernameOrEmail, password){
    return fetchJSON('/auth/login', { method:'POST', body: JSON.stringify({ usernameOrEmail, password }) });
  }
  async function signup(username, email, password){
    return fetchJSON('/auth/signup', { method:'POST', body: JSON.stringify({ username, email, password }) });
  }

  // helper to wire login form by id
  function wireLoginForm(formId){
    const f = document.getElementById(formId);
    if(!f) return;
    f.addEventListener('submit', async (e)=>{
      e.preventDefault();
      const data = new FormData(f);
      const userOrEmail = data.get('username') || data.get('usernameOrEmail');
      const password = data.get('password');
      try{
        const res = await login(userOrEmail, password);
        setToken(res.token);
        setUser(res.user);
        alert('Logged in as ' + res.user.username);
        location.href = 'profile.html';
      }catch(err){
        alert(err.body?.error || (err.body||err).error || 'Login failed');
      }
    });
  }

  // wire signup
  function wireSignupForm(formId){
    const f = document.getElementById(formId);
    if(!f) return;
    f.addEventListener('submit', async (e)=>{
      e.preventDefault();
      const data = new FormData(f);
      const username = data.get('username');
      const email = data.get('email');
      const password = data.get('password');
      try{
        const res = await signup(username, email, password);
        setToken(res.token);
        setUser(res.user);
        alert('Account created: ' + res.user.username);
        location.href = 'profile.html';
      }catch(err){
        alert(err.body?.error || 'Signup failed');
      }
    });
  }

  // On load: update nav if logged in
  function decorateNav(){
    const navUser = document.getElementById('nav-user');
    if(!navUser) return;
    const user = getUser();
    if(user){
      navUser.innerHTML = `Hello, <strong>${user.username}</strong> • <a href="profile.html" style="color:#fff">Profile</a> • <a href="#" id="logout-link" style="color:#fff">Logout</a>`;
      const lg = document.getElementById('logout-link');
      if(lg) lg.addEventListener('click', (e)=>{ e.preventDefault(); logout(); });
    } else {
      navUser.innerHTML = `<a href="login.html" style="color:#fff">Log in</a>`;
    }
  }

  return {
    fetchJSON, login, signup, setToken, getToken, setUser, getUser, logout, wireLoginForm, wireSignupForm, decorateNav
  };
})();

// Auto run nav decoration
document.addEventListener('DOMContentLoaded', ()=> {
  if(typeof KORDOT !== 'undefined' && KORDOT.decorateNav) {
    KORDOT.decorateNav();
  }
});
EOF

cat > index.html <<'EOF'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Kordot Revival — Home</title>
  <link rel="stylesheet" href="assets/styles.css">
</head>
<body>
  <header>
    <div class="logo">KORDOT</div>
    <nav>
      <a href="index.html">Home</a>
      <a href="games.html">Games</a>
      <a href="catalog.html">Catalog</a>
      <a href="profile.html">Profile</a>
    </nav>
    <div id="nav-user" class="nav-user"></div>
  </header>

  <main class="wrap">
    <div class="card">
      <h1>Welcome to the Kordot Revival</h1>
      <p class="muted">Fan-made revival demo. Profiles, games, inventory and more are served by the demo backend.</p>
      <p>Try logging in as <strong>guest</strong> with password <code>password</code> (seeded demo account).</p>
    </div>

    <div class="card">
      <h2>Featured Games</h2>
      <div id="featured" class="grid"></div>
    </div>
  </main>

  <footer class="footer">&copy; 2026 Kordot Revival — Fan-made demo</footer>

  <script src="assets/app.js"></script>
  <script>
    // Set backend URL if needed (change to your deployed backend URL)
    // window.__API_BASE__ = 'https://your-backend.onrender.com'; // uncomment and edit after deployment

    async function loadFeatured(){
      try{
        const games = await KORDOT.fetchJSON('/games');
        const el = document.getElementById('featured');
        el.innerHTML = games.map(g => `
          <div class="card">
            <h3>${g.title}</h3>
            <p class="muted">${g.description}</p>
            <p><a class="btn" href="game.html?slug=${encodeURIComponent(g.slug)}">Play</a></p>
          </div>
        `).join('');
      }catch(e){
        console.error(e);
      }
    }
    loadFeatured();
  </script>
</body>
</html>
EOF

cat > login.html <<'EOF'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Login - Kordot</title>
  <link rel="stylesheet" href="assets/styles.css">
</head>
<body>
  <header>
    <div class="logo">KORDOT</div>
    <nav>
      <a href="index.html">Home</a>
      <a href="signup.html">Sign Up</a>
    </nav>
    <div id="nav-user" class="nav-user"></div>
  </header>

  <main class="wrap">
    <div class="card">
      <h1>Log In</h1>
      <form id="login-form">
        <label>Username or Email
          <input name="usernameOrEmail" type="text" required>
        </label>
        <label>Password
          <input name="password" type="password" required>
        </label>
        <p><button class="btn" type="submit">Log In</button></p>
      </form>
    </div>
  </main>

  <footer class="footer">&copy; 2026 Kordot Revival</footer>

  <script src="assets/app.js"></script>
  <script>
    // window.__API_BASE__ = 'https://your-backend.onrender.com';
    KORDOT.wireLoginForm('login-form');
  </script>
</body>
</html>
EOF

cat > signup.html <<'EOF'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Sign Up - Kordot</title>
  <link rel="stylesheet" href="assets/styles.css">
</head>
<body>
  <header>
    <div class="logo">KORDOT</div>
    <nav>
      <a href="index.html">Home</a>
      <a href="login.html">Log In</a>
    </nav>
    <div id="nav-user" class="nav-user"></div>
  </header>

  <main class="wrap">
    <div class="card">
      <h1>Create Account</h1>
      <form id="signup-form">
        <label>Username
          <input name="username" type="text" required>
        </label>
        <label>Email
          <input name="email" type="email" required>
        </label>
        <label>Password
          <input name="password" type="password" required>
        </label>
        <p><button class="btn" type="submit">Sign Up</button></p>
      </form>
    </div>
  </main>

  <footer class="footer">&copy; 2026 Kordot Revival</footer>

  <script src="assets/app.js"></script>
  <script>
    // window.__API_BASE__ = 'https://your-backend.onrender.com';
    KORDOT.wireSignupForm('signup-form');
  </script>
</body>
</html>
EOF

cat > profile.html <<'EOF'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Profile - Kordot</title>
  <link rel="stylesheet" href="assets/styles.css">
</head>
<body>
  <header>
    <div class="logo">KORDOT</div>
    <nav>
      <a href="index.html">Home</a>
      <a href="games.html">Games</a>
      <a href="inventory.html">Inventory</a>
    </nav>
    <div id="nav-user" class="nav-user"></div>
  </header>

  <main class="wrap">
    <div id="profile-card" class="card">
      <h1 id="profile-username">Profile</h1>
      <p id="profile-bio" class="muted"></p>
      <p id="profile-stats" class="small muted"></p>

      <div id="profile-actions"></div>
    </div>

    <div class="card">
      <h2>Inventory</h2>
      <div id="inventory-list" class="grid"></div>
    </div>
  </main>

  <footer class="footer">&copy; 2026 Kordot Revival</footer>

  <script src="assets/app.js"></script>
  <script>
    // window.__API_BASE__ = 'https://your-backend.onrender.com';
    async function loadProfile(){
      try{
        const user = KORDOT.getUser();
        const username = new URLSearchParams(location.search).get('u') || (user && user.username) || 'guest';
        const p = await KORDOT.fetchJSON('/profile/' + username);
        document.getElementById('profile-username').textContent = p.username;
        document.getElementById('profile-bio').textContent = p.bio || '';
        document.getElementById('profile-stats').textContent = 'Member since: ' + new Date(p.member_since).toLocaleDateString() + ' • Inventory: ' + p.inventory_count;

        // Load inventory
        const items = await KORDOT.fetchJSON('/inventory/' + username);
        const list = document.getElementById('inventory-list');
        list.innerHTML = items.map(it => `<div class="card">${it.item_name}</div>`).join('');
      }catch(err){
        console.error(err);
        document.getElementById('profile-card').innerHTML = '<p class="muted">Could not load profile.</p>';
      }
    }
    loadProfile();
  </script>
</body>
</html>
EOF

cat > games.html <<'EOF'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Games - Kordot</title>
  <link rel="stylesheet" href="assets/styles.css">
</head>
<body>
  <header>
    <div class="logo">KORDOT</div>
    <nav>
      <a href="index.html">Home</a>
      <a href="games.html">Games</a>
      <a href="create.html">Create</a>
    </nav>
    <div id="nav-user" class="nav-user"></div>
  </header>

  <main class="wrap">
    <h1>Games</h1>
    <div id="games-grid" class="grid"></div>
  </main>

  <footer class="footer">&copy; 2026 Kordot Revival</footer>

  <script src="assets/app.js"></script>
  <script>
    // window.__API_BASE__ = 'https://your-backend.onrender.com';
    async function loadGames(){
      try{
        const games = await KORDOT.fetchJSON('/games');
        const grid = document.getElementById('games-grid');
        grid.innerHTML = games.map(g => `
          <div class="card">
            <h3>${g.title}</h3>
            <p class="muted">${g.description}</p>
            <p><a class="btn" href="game.html?slug=${encodeURIComponent(g.slug)}">Play</a></p>
          </div>
        `).join('');
      }catch(e){
        console.error(e);
      }
    }
    loadGames();
  </script>
</body>
</html>
EOF

# ------------- BACKEND FILES -------------
cat > backend/package.json <<'EOF'
{
  "name": "kordot-backend",
  "version": "0.3.0",
  "description": "Demo backend for Kordot / old-ROBLOX revival (express + sqlite)",
  "main": "server-start.js",
  "scripts": {
    "start": "node server-start.js",
    "dev": "nodemon server-start.js"
  },
  "dependencies": {
    "better-sqlite3": "^8.2.0",
    "bcryptjs": "^2.4.3",
    "cors": "^2.8.5",
    "dotenv": "^16.0.0",
    "express": "^4.18.2",
    "jsonwebtoken": "^9.0.0",
    "serverless-http": "^3.0.0"
  },
  "devDependencies": {
    "nodemon": "^2.0.22"
  },
  "engines": {
    "node": ">=18"
  }
}
EOF

cat > backend/app.js <<'EOF'
require('dotenv').config();
const express = require('express');
const cors = require('cors');

// Ensure DB initializes
const db = require('./db');

const authRoutes = require('./routes/auth');
const gamesRoutes = require('./routes/games');
const profileRoutes = require('./routes/profile');
const inventoryRoutes = require('./routes/inventory');
const groupsRoutes = require('./routes/groups');
const messagesRoutes = require('./routes/messages');
const tradesRoutes = require('./routes/trades');
const leaderboardRoutes = require('./routes/leaderboard');
const storeRoutes = require('./routes/store');

const app = express();

app.use(cors({
  origin: process.env.CORS_ORIGIN || '*' // lock down in production
}));
app.use(express.json());

// Mount routes
app.use('/api/auth', authRoutes);
app.use('/api/games', gamesRoutes);
app.use('/api/profile', profileRoutes);
app.use('/api/inventory', inventoryRoutes);
app.use('/api/groups', groupsRoutes);
app.use('/api/messages', messagesRoutes);
app.use('/api/trades', tradesRoutes);
app.use('/api/leaderboard', leaderboardRoutes);
app.use('/api/store', storeRoutes);

// Health check
app.get('/api/health', (req, res) => res.json({ status: 'ok', env: process.env.NODE_ENV || 'development' }));

module.exports = app;
EOF

cat > backend/server-start.js <<'EOF'
const app = require('./app');
const PORT = process.env.PORT || 3000;

app.listen(PORT, () => {
  console.log(`API listening on port ${PORT}`);
});
EOF

cat > backend/db.js <<'EOF'
const Database = require('better-sqlite3');
const path = require('path');

const file = process.env.SQLITE_FILE || path.join(__dirname, 'data.db');
const db = new Database(file);

db.pragma('foreign_keys = ON');

db.exec(`
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT UNIQUE,
  email TEXT UNIQUE,
  password_hash TEXT,
  bio TEXT DEFAULT '',
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS games (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  slug TEXT UNIQUE,
  title TEXT,
  description TEXT,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS inventory (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER,
  item_name TEXT,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS groups (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  slug TEXT UNIQUE,
  name TEXT,
  description TEXT,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS group_members (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  group_id INTEGER,
  user_id INTEGER,
  role TEXT DEFAULT 'member',
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY(group_id) REFERENCES groups(id) ON DELETE CASCADE,
  FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  from_user INTEGER,
  to_user INTEGER,
  body TEXT,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY(from_user) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY(to_user) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS trades (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  from_user INTEGER,
  to_user INTEGER,
  offered TEXT,
  requested TEXT,
  status TEXT DEFAULT 'pending',
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY(from_user) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY(to_user) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS leaderboard (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  player TEXT,
  score INTEGER DEFAULT 0,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS store_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT,
  price INTEGER DEFAULT 0,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);
`);

const gcount = db.prepare('SELECT COUNT(*) AS c FROM games').get().c;
if (gcount === 0) {
  const insert = db.prepare('INSERT INTO games (slug, title, description) VALUES (?, ?, ?)');
  insert.run('adventure-isles', 'Adventure Isles', 'Explore islands and find treasures.');
  insert.run('obby-challenge', 'Obby Challenge', 'Classic obstacle course challenge.');
  insert.run('tycoon-empire', 'Tycoon Empire', 'Build your tycoon business.');
}

const scount = db.prepare('SELECT COUNT(*) AS c FROM store_items').get().c;
if (scount === 0) {
  const s = db.prepare('INSERT INTO store_items (name, price) VALUES (?, ?)');
  s.run('Robux Pack (100)', 100);
  s.run('Starter Hat', 25);
  s.run('Speed Boots', 50);
}

const lcount = db.prepare('SELECT COUNT(*) AS c FROM leaderboard').get().c;
if (lcount === 0) {
  const l = db.prepare('INSERT INTO leaderboard (player, score) VALUES (?, ?)');
  l.run('PlayerA', 9870);
  l.run('PlayerB', 9120);
  l.run('PlayerC', 8500);
}

const ucount = db.prepare('SELECT COUNT(*) AS c FROM users').get().c;
if (ucount === 0) {
  const bcrypt = require('bcryptjs');
  const hash = bcrypt.hashSync('password', 10);
  const u = db.prepare('INSERT INTO users (username, email, password_hash, bio) VALUES (?, ?, ?, ?)');
  u.run('guest', 'guest@example.com', hash, 'Demo user for the revival site');
}

module.exports = db;
EOF

cat > backend/middleware/auth.js <<'EOF'
const jwt = require('jsonwebtoken');
const JWT_SECRET = process.env.JWT_SECRET || 'dev-secret';

function requireAuth(req, res, next) {
  const auth = req.headers.authorization;
  if (!auth || !auth.startsWith('Bearer ')) return res.status(401).json({ error: 'Missing token' });
  const token = auth.slice(7);
  try {
    const payload = jwt.verify(token, JWT_SECRET);
    req.user = payload;
    next();
  } catch (err) {
    res.status(401).json({ error: 'Invalid token' });
  }
}

module.exports = requireAuth;
EOF

cat > backend/routes/auth.js <<'EOF'
const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const db = require('../db');

const router = express.Router();
const JWT_SECRET = process.env.JWT_SECRET || 'dev-secret';

router.post('/signup', async (req, res) => {
  const { username, email, password } = req.body;
  if (!username || !email || !password) return res.status(400).json({ error: 'Missing fields' });

  try {
    const hash = await bcrypt.hash(password, 10);
    const stmt = db.prepare('INSERT INTO users (username, email, password_hash) VALUES (?, ?, ?)');
    const info = stmt.run(username, email, hash);
    const user = { id: info.lastInsertRowid, username, email };
    const token = jwt.sign(user, JWT_SECRET, { expiresIn: '7d' });
    res.json({ user, token });
  } catch (err) {
    if (err && err.code === 'SQLITE_CONSTRAINT_UNIQUE') {
      return res.status(409).json({ error: 'Username or email already exists' });
    }
    console.error(err);
    res.status(500).json({ error: 'Server error' });
  }
});

router.post('/login', async (req, res) => {
  const { usernameOrEmail, password } = req.body;
  if (!usernameOrEmail || !password) return res.status(400).json({ error: 'Missing fields' });

  const row = db.prepare('SELECT id, username, email, password_hash FROM users WHERE username = ? OR email = ?')
    .get(usernameOrEmail, usernameOrEmail);
  if (!row) return res.status(401).json({ error: 'Invalid credentials' });

  const ok = await bcrypt.compare(password, row.password_hash);
  if (!ok) return res.status(401).json({ error: 'Invalid credentials' });

  const user = { id: row.id, username: row.username, email: row.email };
  const token = jwt.sign(user, JWT_SECRET, { expiresIn: '7d' });
  res.json({ user, token });
});

module.exports = router;
EOF

cat > backend/routes/games.js <<'EOF'
const express = require('express');
const db = require('../db');
const router = express.Router();

router.get('/', (req, res) => {
  const rows = db.prepare('SELECT id, slug, title, description FROM games ORDER BY id DESC').all();
  res.json(rows);
});

router.get('/:slug', (req, res) => {
  const g = db.prepare('SELECT id, slug, title, description FROM games WHERE slug = ?').get(req.params.slug);
  if (!g) return res.status(404).json({ error: 'Not found' });
  res.json(g);
});

module.exports = router;
EOF

cat > backend/routes/profile.js <<'EOF'
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');

const router = express.Router();

router.get('/:username', (req, res) => {
  const u = db.prepare('SELECT id, username, bio, created_at FROM users WHERE username = ?').get(req.params.username);
  if (!u) return res.status(404).json({ error: 'Not found' });

  const count = db.prepare('SELECT COUNT(*) AS c FROM inventory WHERE user_id = ?').get(u.id).c;
  res.json({ username: u.username, bio: u.bio || '', member_since: u.created_at, inventory_count: count });
});

router.put('/', requireAuth, (req, res) => {
  const { bio } = req.body;
  if (typeof bio !== 'string') return res.status(400).json({ error: 'Invalid bio' });

  const info = db.prepare('UPDATE users SET bio = ? WHERE id = ?').run(bio, req.user.id);
  if (info.changes === 0) return res.status(404).json({ error: 'User not found' });
  res.json({ ok: true });
});

module.exports = router;
EOF

cat > backend/routes/inventory.js <<'EOF'
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');

const router = express.Router();

router.get('/:username', (req, res) => {
  const user = db.prepare('SELECT id FROM users WHERE username = ?').get(req.params.username);
  if (!user) return res.status(404).json({ error: 'User not found' });
  const items = db.prepare('SELECT id, item_name, created_at FROM inventory WHERE user_id = ?').all(user.id);
  res.json(items);
});

router.post('/', requireAuth, (req, res) => {
  const { item_name } = req.body;
  if (!item_name || typeof item_name !== 'string') return res.status(400).json({ error: 'Missing item_name' });

  const stmt = db.prepare('INSERT INTO inventory (user_id, item_name) VALUES (?, ?)');
  const info = stmt.run(req.user.id, item_name);
  res.json({ id: info.lastInsertRowid, item_name });
});

module.exports = router;
EOF

cat > backend/routes/groups.js <<'EOF'
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');

const router = express.Router();

router.get('/', (req, res) => {
  const rows = db.prepare('SELECT id, slug, name, description FROM groups ORDER BY id DESC').all();
  res.json(rows);
});

router.get('/:slug', (req, res) => {
  const g = db.prepare('SELECT id, slug, name, description FROM groups WHERE slug = ?').get(req.params.slug);
  if (!g) return res.status(404).json({ error: 'Not found' });
  const members = db.prepare(`SELECT u.username FROM group_members gm JOIN users u ON gm.user_id = u.id WHERE gm.group_id = ?`).all(g.id);
  res.json({ ...g, members: members.map(m => m.username) });
});

router.post('/:slug/join', requireAuth, (req, res) => {
  const g = db.prepare('SELECT id FROM groups WHERE slug = ?').get(req.params.slug);
  if (!g) return res.status(404).json({ error: 'Group not found' });
  const exists = db.prepare('SELECT id FROM group_members WHERE group_id = ? AND user_id = ?').get(g.id, req.user.id);
  if (exists) return res.status(400).json({ error: 'Already a member' });
  const stmt = db.prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)');
  const info = stmt.run(g.id, req.user.id);
  res.json({ ok: true });
});

module.exports = router;
EOF

cat > backend/routes/messages.js <<'EOF'
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');

const router = express.Router();

router.get('/:username', (req, res) => {
  const user = db.prepare('SELECT id FROM users WHERE username = ?').get(req.params.username);
  if (!user) return res.status(404).json({ error: 'User not found' });
  const msgs = db.prepare('SELECT m.id, u.username as from, m.body, m.created_at FROM messages m JOIN users u ON m.from_user = u.id WHERE m.to_user = ? ORDER BY m.created_at DESC').all(user.id);
  res.json(msgs);
});

router.post('/', requireAuth, (req, res) => {
  const { to_username, body } = req.body;
  if (!to_username || !body) return res.status(400).json({ error: 'Missing fields' });
  const to = db.prepare('SELECT id FROM users WHERE username = ?').get(to_username);
  if (!to) return res.status(404).json({ error: 'Recipient not found' });
  const stmt = db.prepare('INSERT INTO messages (from_user, to_user, body) VALUES (?, ?, ?)');
  const info = stmt.run(req.user.id, to.id, body);
  res.json({ id: info.lastInsertRowid, ok: true });
});

module.exports = router;
EOF

cat > backend/routes/trades.js <<'EOF'
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');

const router = express.Router();

router.post('/', requireAuth, (req, res) => {
  const { to_username, offered, requested } = req.body;
  if (!to_username || !offered || !requested) return res.status(400).json({ error: 'Missing fields' });
  const to = db.prepare('SELECT id FROM users WHERE username = ?').get(to_username);
  if (!to) return res.status(404).json({ error: 'Recipient not found' });
  const stmt = db.prepare('INSERT INTO trades (from_user, to_user, offered, requested) VALUES (?, ?, ?, ?)');
  const info = stmt.run(req.user.id, to.id, offered, requested);
  res.json({ id: info.lastInsertRowid, ok: true });
});

router.get('/incoming', requireAuth, (req, res) => {
  const rows = db.prepare('SELECT t.id, u.username as from, t.offered, t.requested, t.status, t.created_at FROM trades t JOIN users u ON t.from_user = u.id WHERE t.to_user = ? ORDER BY t.created_at DESC').all(req.user.id);
  res.json(rows);
});

module.exports = router;
EOF

cat > backend/routes/leaderboard.js <<'EOF'
const express = require('express');
const db = require('../db');
const router = express.Router();

router.get('/', (req, res) => {
  const rows = db.prepare('SELECT id, player, score FROM leaderboard ORDER BY score DESC LIMIT 50').all();
  res.json(rows);
});

router.post('/', (req, res) => {
  const { player, score } = req.body;
  if (!player || typeof score !== 'number') return res.status(400).json({ error: 'Missing fields' });
  const existing = db.prepare('SELECT id FROM leaderboard WHERE player = ?').get(player);
  if (existing) {
    db.prepare('UPDATE leaderboard SET score = ? WHERE id = ?').run(score, existing.id);
    return res.json({ ok: true });
  }
  const info = db.prepare('INSERT INTO leaderboard (player, score) VALUES (?, ?)').run(player, score);
  res.json({ id: info.lastInsertRowid });
});

module.exports = router;
EOF

cat > backend/routes/store.js <<'EOF'
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');

const router = express.Router();

router.get('/', (req, res) => {
  const items = db.prepare('SELECT id, name, price FROM store_items ORDER BY id DESC').all();
  res.json(items);
});

router.post('/purchase', requireAuth, (req, res) => {
  const { item_id } = req.body;
  if (!item_id) return res.status(400).json({ error: 'Missing item_id' });
  const item = db.prepare('SELECT id, name FROM store_items WHERE id = ?').get(item_id);
  if (!item) return res.status(404).json({ error: 'Item not found' });
  const info = db.prepare('INSERT INTO inventory (user_id, item_name) VALUES (?, ?)').run(req.user.id, item.name);
  res.json({ ok: true, inventory_item_id: info.lastInsertRowid });
});

module.exports = router;
EOF

cat > backend/.gitignore <<'EOF'
node_modules/
data.db
.env
EOF

cat > backend/Dockerfile <<'EOF'
# Simple Dockerfile for the demo backend
FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
RUN npm ci --production
COPY . .
ENV PORT=3000
EXPOSE 3000
CMD ["node", "server-start.js"]
EOF

cat > backend/README.md <<'EOF'
# Kordot backend (demo)

Quick start (local):
1. CD into this folder:
   cd backend
2. Install dependencies:
   npm install
3. Create a .env file (optional) with:
   JWT_SECRET=your_jwt_secret
   SQLITE_FILE=./data.db
4. Run:
   npm start
5. API endpoints:
   - GET /api/health
   - POST /api/auth/signup { username, email, password }
   - POST /api/auth/login { usernameOrEmail, password }
   - GET /api/games
   - GET /api/games/:slug
   - GET /api/profile/:username
   - PUT /api/profile  (bearer token required) { bio }
   - GET /api/inventory/:username
   - POST /api/inventory (bearer token required) { item_name }
   - GET /api/groups
   - GET /api/groups/:slug
   - POST /api/groups/:slug/join (bearer token required)
   - GET /api/messages/:username
   - POST /api/messages (bearer token required) { to_username, body }
   - POST /api/trades (bearer token required) { to_username, offered, requested }
   - GET /api/trades/incoming (bearer token required)
   - GET /api/leaderboard
   - POST /api/leaderboard { player, score }
   - GET /api/store
   - POST /api/store/purchase (bearer token required) { item_id }

Serverless compatibility:
- The Express `app` is exported from app.js. You can reuse it in serverless platforms (e.g., Vercel) by wrapping with serverless-http.

Security / Production notes:
- Do NOT use the default JWT_SECRET in production.
- Use a managed DB (Postgres) for persistence on multi-instance hosts.
- Add HTTPS, rate limiting, input validation, and logging before accepting real user accounts.
EOF

# ------------- DEPLOYMENT & CI -------------
cat > render.yaml <<'EOF'
services:
  - type: web
    name: kordot-backend
    env: docker
    branch: main
    dockerfilePath: backend/Dockerfile
    plan: free
    region: oregon
    # Note: set env vars (JWT_SECRET, etc.) in the Render dashboard after creating the service.
EOF

cat > .github/workflows/docker-deploy.yml <<'EOF'
name: Build and push Docker image

on:
  push:
    branches:
      - main

jobs:
  build-and-push:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Set up QEMU
        uses: docker/setup-qemu-action@v2

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

      - name: Login to DockerHub
        uses: docker/login-action@v2
        with:
          username: ${{ secrets.DOCKERHUB_USERNAME }}
          password: ${{ secrets.DOCKERHUB_TOKEN }}

      - name: Build and push
        uses: docker/build-push-action@v5
        with:
          context: ./backend
          file: ./backend/Dockerfile
          push: true
          tags: ${{ secrets.DOCKERHUB_USERNAME }}/kordot-backend:latest
EOF

# ------------- FINISH: git ops -------------
echo "Creating git branch $BRANCH..."
git checkout -b "$BRANCH"

echo "Adding files..."
git add .

echo "Committing..."
git commit -m "$COMMIT_MSG"

echo "Pushing branch to $REMOTE_NAME..."
git push -u "$REMOTE_NAME" "$BRANCH"

# Try to create PR if gh CLI is available
if command -v gh >/dev/null 2>&1; then
  echo "gh CLI found. Creating Pull Request..."
  # create pr, open in browser
  gh pr create --title "$PR_TITLE" --body "$PR_BODY" --base main --head "$BRANCH" --web || {
    echo "gh pr create failed (you can create PR manually)."
  }
else
  echo "gh CLI not found. To create a PR, visit your repository and open a PR from $BRANCH to main."
fi

echo "Done."
echo
echo "Next steps:"
echo " 1) Merge the PR on GitHub to main."
echo " 2) Deploy backend (Render): create a Web Service using backend/Dockerfile or render.yaml."
echo " 3) Set JWT_SECRET and CORS_ORIGIN in Render env. Example CORS_ORIGIN=https://coolboyoldblox.github.io"
echo " 4) After deploy, set window.__API_BASE__ in your HTML pages to the Render URL (before assets/app.js)."
echo
echo "Local quick test (optional):"
echo " cd backend && npm install && npm start"
echo " Serve frontend: python3 -m http.server 8000 (from repo root) and set window.__API_BASE__ = 'http://localhost:3000' in pages"