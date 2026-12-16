// The server reads this to render only the card list (mobile cards or desktop table) the
// viewport will show - see ViewportHelper#card_list_layouts. innerWidth is the width CSS media
// queries match against, scrollbar included, so it agrees with Tailwind's breakpoints.
export const VIEWPORT_COOKIE = "viewport_width";

export function writeViewportCookie() {
  document.cookie = `${VIEWPORT_COOKIE}=${window.innerWidth}; path=/; max-age=31536000; SameSite=Lax`;
}

export function viewportCookieSaved() {
  return document.cookie.split("; ").some((pair) => pair.startsWith(`${VIEWPORT_COOKIE}=`));
}
