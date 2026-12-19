const KEY = 'genzvid-desktop-return-v3';
export async function finishDesktopSignIn(session) {
    let pending; try { pending = JSON.parse(sessionStorage.getItem(KEY) || 'null') } catch { return false }
    if (!pending || !session?.access_token || !session?.refresh_token) return false;
    if (!Number.isInteger(pending.port) || pending.port < 1024 || pending.port > 65535 || !/^[a-f0-9]{64}$/.test(pending.state) || Date.now() - pending.created > 300000) { sessionStorage.removeItem(KEY); return false }
    sessionStorage.removeItem(KEY);
    const fragment = new URLSearchParams({ state: pending.state, access_token: session.access_token, refresh_token: session.refresh_token });
    location.replace(`http://127.0.0.1:${pending.port}/callback#${fragment}`);
    return true;
}
