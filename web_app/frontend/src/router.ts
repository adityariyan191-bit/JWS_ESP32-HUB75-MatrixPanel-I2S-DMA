// Pengelola rute SPA terpadu (History API + dukungan bookmark hash lama)

export type PageId =
  | 'landing'
  | 'ota'
  | 'pricing'
  | 'sync'
  | 'login'
  | 'register'
  | 'portal'
  | 'admin';

export const PAGE_PATH: Record<PageId, string> = {
  landing: '/',
  ota: '/ota',
  pricing: '/pricing',
  sync: '/sinkronisasi',
  login: '/login',
  register: '/register',
  portal: '/portal',
  admin: '/admin',
};

export const PAGE_TITLE: Record<PageId, string> = {
  landing: 'JWS Al-JANNAH — Panel Sholat Digital & Cloud OTA',
  ota: 'Update APK & Firmware OTA — JWS Al-JANNAH',
  pricing: 'Kalkulator Harga & Paket — JWS Al-JANNAH',
  sync: 'Arsitektur Sinkronisasi AP/STA — JWS Al-JANNAH',
  login: 'Masuk Akun — JWS Al-JANNAH',
  register: 'Daftar Akun Customer — JWS Al-JANNAH',
  portal: 'Portal Perangkat & Lisensi — JWS Al-JANNAH',
  admin: 'Admin Studio — JWS Al-JANNAH',
};

/** Memetakan pathname/hash browser ke PageId yang konsisten. */
export function parseLokasiAplikasi(loc: Pick<Location, 'pathname' | 'hash'> = window.location): {
  page: PageId;
  migratedPath: string | null;
} {
  const pathClean = loc.pathname.replace(/\/+$/, '').toLowerCase() || '/';
  const hashClean = loc.hash.replace(/^#\/?/, '').toLowerCase();

  if (pathClean === '/' && hashClean) {
    const hashMap: Record<string, PageId> = {
      ota: 'ota',
      downloads: 'ota',
      pricing: 'pricing',
      sinkronisasi: 'sync',
      sync: 'sync',
      login: 'login',
      masuk: 'login',
      register: 'register',
      daftar: 'register',
      portal: 'portal',
      admin: 'admin',
      beranda: 'landing',
    };
    const mapped = hashMap[hashClean];
    if (mapped) {
      return { page: mapped, migratedPath: PAGE_PATH[mapped] };
    }
  }

  switch (pathClean) {
    case '/ota':
    case '/downloads':
      return { page: 'ota', migratedPath: pathClean === '/ota' ? null : PAGE_PATH.ota };
    case '/pricing':
      return { page: 'pricing', migratedPath: null };
    case '/sinkronisasi':
    case '/sync':
      return { page: 'sync', migratedPath: pathClean === '/sinkronisasi' ? null : PAGE_PATH.sync };
    case '/login':
    case '/masuk':
      return { page: 'login', migratedPath: pathClean === '/login' ? null : PAGE_PATH.login };
    case '/register':
    case '/daftar':
      return { page: 'register', migratedPath: pathClean === '/register' ? null : PAGE_PATH.register };
    case '/portal':
      return { page: 'portal', migratedPath: null };
    case '/admin':
      return { page: 'admin', migratedPath: null };
    default:
      return { page: 'landing', migratedPath: pathClean === '/' ? null : PAGE_PATH.landing };
  }
}

/** Membaca query `?next=...` aman hanya untuk rute internal. */
export function bacaRedirectTujuan(search: string = window.location.search): PageId | null {
  const params = new URLSearchParams(search);
  const raw = (params.get('next') || '').trim().toLowerCase();
  if (!raw.startsWith('/') || raw.startsWith('//')) return null;
  if (raw === '/portal') return 'portal';
  if (raw === '/admin') return 'admin';
  if (raw === '/ota') return 'ota';
  if (raw === '/pricing') return 'pricing';
  if (raw === '/sinkronisasi') return 'sync';
  return null;
}

export function bangunUrlAplikasi(page: PageId, nextTarget?: PageId | null): string {
  const base = PAGE_PATH[page];
  if ((page === 'login' || page === 'register') && nextTarget && nextTarget !== 'login' && nextTarget !== 'register') {
    return `${base}?next=${encodeURIComponent(PAGE_PATH[nextTarget])}`;
  }
  return base;
}
