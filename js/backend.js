// Speicher: lokal (ohne Konto) oder Firebase (Konten, Freunde, Online-Duelle).
import { firebaseConfig } from './config.js';

const emptyState = () => ({ xp: 0, cards: {}, friends: [], starter: false, stats: { wins: 0, duels: 0, photos: 0 } });
export const NAME_RE = /^[a-zA-Z0-9_]{3,16}$/;

// ───────────────────────── Lokal ─────────────────────────
class LocalBackend {
  online = false;
  user = null;
  async init() {
    const name = localStorage.getItem('sj.name');
    this.user = name ? { uid: 'local', name } : null;
    return this.user;
  }
  async signUp(name) { localStorage.setItem('sj.name', name); this.user = { uid: 'local', name }; return this.user; }
  signIn(name) { return this.signUp(name); }
  async signOut() { localStorage.removeItem('sj.name'); this.user = null; }
  async loadState() { return { ...emptyState(), ...JSON.parse(localStorage.getItem('sj.state') || '{}') }; }
  async saveState(s) { localStorage.setItem('sj.state', JSON.stringify(s)); }
  async savePhoto(id, img) {
    try { localStorage.setItem('sj.photo.' + id, img); } catch { /* Speicher voll – Karte bleibt ohne Foto */ }
  }
  async getPhoto(uid, id) { return localStorage.getItem('sj.photo.' + id); }
}

// ───────────────────────── Firebase ─────────────────────────
const FB = 'https://www.gstatic.com/firebasejs/10.14.1/';
const mail = name => name.toLowerCase() + '@spieler.spotjagd.app';

class FirebaseBackend {
  online = true;
  user = null;
  photoCache = new Map();

  async init() {
    const [app, auth, fs] = await Promise.all([
      import(FB + 'firebase-app.js'), import(FB + 'firebase-auth.js'), import(FB + 'firebase-firestore.js')]);
    this.a = auth; this.f = fs;
    const fbApp = app.initializeApp(firebaseConfig);
    this.auth = auth.getAuth(fbApp);
    this.db = fs.getFirestore(fbApp);
    const u = await new Promise(res => { const off = auth.onAuthStateChanged(this.auth, x => { off(); res(x); }); });
    if (u) this.user = { uid: u.uid, name: u.displayName || u.email.split('@')[0] };
    return this.user;
  }

  async signUp(name, pw) {
    const { f } = this;
    const taken = await f.getDocs(f.query(f.collection(this.db, 'profiles'), f.where('nameLower', '==', name.toLowerCase())));
    if (!taken.empty) throw new Error('Name ist schon vergeben');
    const cred = await this.a.createUserWithEmailAndPassword(this.auth, mail(name), pw);
    await this.a.updateProfile(cred.user, { displayName: name });
    this.user = { uid: cred.user.uid, name };
    await this.saveState(emptyState());
    return this.user;
  }
  async signIn(name, pw) {
    const cred = await this.a.signInWithEmailAndPassword(this.auth, mail(name), pw);
    this.user = { uid: cred.user.uid, name: cred.user.displayName || name };
    return this.user;
  }
  async signOut() { await this.a.signOut(this.auth); this.user = null; }

  async loadState() {
    const snap = await this.f.getDoc(this.f.doc(this.db, 'users', this.user.uid));
    return { ...emptyState(), ...(snap.exists() ? snap.data() : {}) };
  }
  async saveState(s) {
    const { f } = this, uid = this.user.uid;
    await Promise.all([
      f.setDoc(f.doc(this.db, 'users', uid), s),
      f.setDoc(f.doc(this.db, 'profiles', uid), {
        name: this.user.name, nameLower: this.user.name.toLowerCase(), xp: s.xp,
        cardCount: Object.keys(s.cards).length, wins: s.stats?.wins || 0 }),
    ]);
  }
  async savePhoto(id, img) {
    this.photoCache.set(this.user.uid + '/' + id, img);
    await this.f.setDoc(this.f.doc(this.db, 'users', this.user.uid, 'photos', id), { img });
  }
  async getPhoto(uid, id) {
    const key = uid + '/' + id;
    if (!this.photoCache.has(key)) {
      const snap = await this.f.getDoc(this.f.doc(this.db, 'users', uid, 'photos', id)).catch(() => null);
      this.photoCache.set(key, snap?.exists() ? snap.data().img : null);
    }
    return this.photoCache.get(key);
  }

  // Freunde
  async findUser(name) {
    const { f } = this;
    const r = await f.getDocs(f.query(f.collection(this.db, 'profiles'), f.where('nameLower', '==', name.toLowerCase())));
    return r.empty ? null : { uid: r.docs[0].id, ...r.docs[0].data() };
  }
  async getProfiles(uids) {
    const { f } = this;
    return Promise.all(uids.map(async uid => {
      const s = await f.getDoc(f.doc(this.db, 'profiles', uid)).catch(() => null);
      return s?.exists() ? { uid, ...s.data() } : null;
    })).then(l => l.filter(Boolean));
  }

  // Duelle
  async createDuel(opp, deck) {
    const { f } = this, me = this.user;
    const ref = await f.addDoc(f.collection(this.db, 'duels'), {
      players: [me.uid, opp.uid], names: { [me.uid]: me.name, [opp.uid]: opp.name },
      from: me.uid, status: 'pending', decks: { [me.uid]: deck }, picks: {}, rewarded: {},
      created: f.serverTimestamp(), size: deck.length,
    });
    return ref.id;
  }
  watchDuels(cb) {
    const { f } = this;
    const q = f.query(f.collection(this.db, 'duels'), f.where('players', 'array-contains', this.user.uid));
    return f.onSnapshot(q, s => cb(s.docs.map(d => ({ id: d.id, ...d.data() }))
      .sort((a, b) => (b.created?.seconds || 0) - (a.created?.seconds || 0))), e => console.warn(e));
  }
  watchDuel(id, cb) {
    return this.f.onSnapshot(this.f.doc(this.db, 'duels', id), s => cb({ id, ...s.data() }));
  }
  acceptDuel(id, deck) {
    return this.f.updateDoc(this.f.doc(this.db, 'duels', id), { ['decks.' + this.user.uid]: deck, status: 'active' });
  }
  declineDuel(id) { return this.f.updateDoc(this.f.doc(this.db, 'duels', id), { status: 'declined' }); }
  pick(id, round, idx) {
    return this.f.updateDoc(this.f.doc(this.db, 'duels', id), { [`picks.${this.user.uid}.r${round}`]: idx });
  }
  finish(id) {
    return this.f.updateDoc(this.f.doc(this.db, 'duels', id), { status: 'done', ['rewarded.' + this.user.uid]: true });
  }
}

export const hasFirebase = !!(firebaseConfig && firebaseConfig.apiKey);
export const backend = hasFirebase ? new FirebaseBackend() : new LocalBackend();
