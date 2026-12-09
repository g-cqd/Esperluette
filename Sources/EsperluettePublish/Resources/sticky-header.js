(() => {
  const root = document.documentElement;
  root.dataset.sticky = "on";
  if (typeof CSS !== "undefined" && CSS.supports && CSS.supports("animation-timeline", "scroll()")) return;
  let scrolled = false;
  const sync = () => {
    const next = window.scrollY > 8;
    if (next !== scrolled) {
      scrolled = next;
      root.dataset.scrolled = next ? "on" : "off";
    }
  };
  window.addEventListener("scroll", sync, { passive: true });
  sync();
})();
