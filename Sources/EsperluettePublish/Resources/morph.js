(() => {
"use strict";
const DEFAULT_MORPH_OPTIONS = Object.freeze({
  exitDuration: 540,
  enterDuration: 720,
  enterDelay: 0,
  heightDuration: 720,
  blur: 8,
  dy: 8,
  exitEasing: "cubic-bezier(0.4, 0, 0.2, 1)",
  enterEasing: "cubic-bezier(0.4, 0, 0.2, 1)",
  heightEasing: "cubic-bezier(0.4, 0, 0.2, 1)",
  nearbyRadius: 120,
  nearbyGap: 40,
  staggerStep: 0,
  slotSelector: "[data-morph-slot]",
  fallbackSelectors: ["header", "main", "footer"],
});
function rectDistance(a, b) {
  if (!a || !b) return Infinity;
  const dx = Math.max(0, a[0] - (b[0] + b[2]), b[0] - (a[0] + a[2]));
  const dy = Math.max(0, a[1] - (b[1] + b[3]), b[1] - (a[1] + a[3]));
  return Math.hypot(dx, dy);
}
function diffSlots(fromSlots, toSlots, options = {}) {
  const cfg = { ...DEFAULT_MORPH_OPTIONS, ...options };
  const nextMap = new Map(toSlots.map((slot) => [slot.id, slot]));
  const plan = [];
  for (const from of fromSlots) {
    const to = nextMap.get(from.id);
    if (to) nextMap.delete(from.id);
    if (to && (from.persist || to.persist || from.key === to.key)) {
      plan.push({ kind: "keep", id: from.id, from, to });
    } else if (to) {
      plan.push({
        kind: "replace",
        id: from.id,
        from,
        to,
        exitDuration: cfg.exitDuration,
        enterDuration: cfg.enterDuration,
        enterDelay: cfg.enterDelay,
      });
    } else {
      plan.push({
        kind: "exit",
        id: from.id,
        from,
        exitDuration: cfg.exitDuration,
      });
    }
  }
  const outgoing = plan.filter((op) => op.kind === "exit" || op.kind === "replace");
  let enterIndex = 0;
  for (const to of nextMap.values()) {
    let delay = cfg.enterDelay + enterIndex * cfg.staggerStep;
    if (to.rect && cfg.nearbyRadius > 0) {
      for (const op of outgoing) {
        if (op.from.rect && rectDistance(op.from.rect, to.rect) <= cfg.nearbyRadius) {
          delay = Math.max(delay, Math.min(op.exitDuration, cfg.enterDelay + cfg.nearbyGap));
        }
      }
    }
    plan.push({
      kind: "enter",
      id: to.id,
      to,
      enterDuration: cfg.enterDuration,
      enterDelay: delay,
    });
    enterIndex += 1;
  }
  return plan;
}
function collectSlots(root, options = {}) {
  const cfg = { ...DEFAULT_MORPH_OPTIONS, ...options };
  let nodes = Array.from(root.querySelectorAll(cfg.slotSelector));
  const useFallback = nodes.length === 0;
  if (useFallback) {
    nodes = cfg.fallbackSelectors
      .map((sel) => root.querySelector(sel))
      .filter(Boolean);
  }
  return nodes.map((element, index) => {
    const explicit = element.getAttribute("data-morph-slot");
    const id = explicit || (useFallback ? element.tagName.toLowerCase() : `slot-${index}`);
    const persist = element.hasAttribute("data-morph-persist");
    const key = element.getAttribute("data-morph-key") ?? element.innerHTML.trim();
    let rect = null;
    if (typeof element.getBoundingClientRect === "function") {
      const box = element.getBoundingClientRect();
      if (box.width > 0 || box.height > 0) {
        rect = [box.left, box.top, box.width, box.height];
      }
    }
    return { id, key, persist, rect, element };
  });
}
function prefersInstantSwap(win = globalThis.window) {
  if (!win || typeof win.matchMedia !== "function") return true;
  if (typeof Element === "undefined" || typeof Element.prototype.animate !== "function") return true;
  return (
    win.matchMedia("(prefers-reduced-motion: reduce)").matches ||
    win.matchMedia("(prefers-reduced-transparency: reduce)").matches
  );
}
function animateSlot(el, { enter, duration, delay = 0, blur, dy, easing, onDone }) {
  el.style.willChange = "filter, opacity, transform";
  const fromY = enter && dy ? `translate3d(0, ${dy}px, 0)` : "translate3d(0, 0, 0)";
  const toY = !enter && dy ? `translate3d(0, ${-dy}px, 0)` : "translate3d(0, 0, 0)";
  const midBlur = Number((blur * (enter ? 0.42 : 0.45)).toFixed(2));
  const frames = enter
    ? [
        { opacity: 0, filter: `blur(${blur}px)`, transform: fromY },
        { opacity: 0.68, filter: `blur(${midBlur}px)`, offset: 0.42 },
        { opacity: 1, filter: "blur(0px)", transform: "translate3d(0, 0, 0)" },
      ]
    : [
        { opacity: 1, filter: "blur(0px)", transform: "translate3d(0, 0, 0)" },
        { opacity: 0.62, filter: `blur(${midBlur}px)`, offset: 0.45 },
        { opacity: 0, filter: `blur(${blur}px)`, transform: toY },
      ];
  const anim = el.animate(frames, { duration, delay, easing, fill: "both" });
  const finish = () => {
    if (typeof onDone === "function") onDone();
    el.style.willChange = "";
    try {
      anim.cancel();
    } catch {}
  };
  const finished = anim.finished.then(finish, finish);
  return { animation: anim, finished };
}
function animateHeight(container, fromHeight, toHeight, { duration, easing, bleed = 36 }) {
  if (!container || Math.abs(toHeight - fromHeight) < 1) {
    return { animation: null, finished: Promise.resolve() };
  }
  const prevOverflow = container.style.overflow;
  const prevClip = container.style.clipPath;
  container.style.overflow = "visible";
  container.style.clipPath = `inset(${-bleed}px ${-bleed}px ${-bleed}px ${-bleed}px)`;
  const anim = container.animate(
    [{ height: `${fromHeight}px` }, { height: `${toHeight}px` }],
    { duration, easing, fill: "both" }
  );
  const cleanup = () => {
    container.style.height = "";
    container.style.overflow = prevOverflow;
    container.style.clipPath = prevClip;
    try {
      anim.cancel();
    } catch {}
  };
  const finished = anim.finished.then(cleanup, cleanup);
  return { animation: anim, finished };
}
function copyAttributes(fromEl, toEl) {
  for (const attr of Array.from(toEl.attributes)) {
    if (!fromEl.hasAttribute(attr.name)) toEl.removeAttribute(attr.name);
  }
  for (const attr of Array.from(fromEl.attributes)) {
    if (toEl.getAttribute(attr.name) !== attr.value) {
      toEl.setAttribute(attr.name, attr.value);
    }
  }
}
function measureContentOffsetTop(host) {
  const first = host.firstElementChild;
  if (!first) return 0;
  return first.getBoundingClientRect().top - host.getBoundingClientRect().top;
}
function makeGhost(sourceEl, doc, topOffsetPx) {
  const ghost = doc.createElement("div");
  ghost.setAttribute("data-morph-ghost", "");
  ghost.setAttribute("aria-hidden", "true");
  ghost.style.cssText =
    `position:absolute;top:0;left:0;right:0;pointer-events:none;z-index:1;margin:0;display:flow-root;`;
  ghost.innerHTML = sourceEl.innerHTML;
  if (ghost.firstElementChild && topOffsetPx <= 0.5) {
    ghost.firstElementChild.style.marginTop = "0px";
  }
  return ghost;
}
async function morphDocument(currentRoot, incomingRoot, options = {}) {
  const cfg = { ...DEFAULT_MORPH_OPTIONS, ...options };
  const doc = currentRoot.ownerDocument || currentRoot;
  const win = doc.defaultView || globalThis.window;
  const fromSlots = collectSlots(currentRoot, cfg);
  const toSlots = collectSlots(incomingRoot, cfg);
  const plan = diffSlots(fromSlots, toSlots, cfg);
  const instant = cfg.instant === true || prefersInstantSwap(win);
  if (instant) {
    for (const op of plan) {
      if (op.kind === "replace") {
        copyAttributes(op.to.element, op.from.element);
        op.from.element.innerHTML = op.to.element.innerHTML;
      } else if (op.kind === "exit") {
        op.from.element.innerHTML = "";
      }
    }
    return { plan, instant: true };
  }
  const activeAnimations = [];
  const ghosts = [];
  const wrappers = [];
  const restoredStyles = [];
  const cleanupAll = () => {
    for (const ghost of ghosts) ghost.remove();
    for (const [host, wrapper, hadCollapsedTop] of wrappers) {
      wrapper.style.opacity = "";
      if (hadCollapsedTop && wrapper.firstElementChild) {
        wrapper.firstElementChild.style.marginTop = "";
      }
      if (wrapper.parentNode === host) {
        host.replaceChildren(...Array.from(wrapper.childNodes));
      }
    }
    for (const anim of activeAnimations) {
      try {
        anim.cancel();
      } catch {}
    }
    for (const [el, prevPos, prevDisplay] of restoredStyles) {
      el.style.position = prevPos;
      el.style.display = prevDisplay;
      el.style.height = "";
      el.style.overflow = "";
      el.style.clipPath = "";
    }
  };
  if (cfg.signal) {
    cfg.signal.addEventListener("abort", cleanupAll, { once: true });
  }
  const bleed = Math.ceil(cfg.blur * 3.5 + cfg.dy + 8);
  const tasks = [];
  for (const op of plan) {
    if (op.kind === "keep") continue;
    if (op.kind === "replace") {
      const host = op.from.element;
      const beforeHeight = host.getBoundingClientRect().height;
      const offsetTop = measureContentOffsetTop(host);
      const ghost = makeGhost(host, doc, offsetTop);
      const cs = win.getComputedStyle(host);
      const prevPos = host.style.position;
      const prevDisplay = host.style.display;
      if (cs.position === "static") host.style.position = "relative";
      if (cs.display === "block") host.style.display = "flow-root";
      restoredStyles.push([host, prevPos, prevDisplay]);
      copyAttributes(op.to.element, host);
      const wrapper = doc.createElement("div");
      wrapper.setAttribute("data-morph-incoming", "");
      wrapper.style.display = "flow-root";
      wrapper.style.opacity = "0";
      wrapper.innerHTML = op.to.element.innerHTML;
      if (wrapper.firstElementChild && offsetTop <= 0.5) {
        wrapper.firstElementChild.style.marginTop = "0px";
      }
      host.replaceChildren(wrapper, ghost);
      ghosts.push(ghost);
      wrappers.push([host, wrapper, offsetTop <= 0.5]);
      const afterHeight = wrapper.getBoundingClientRect().height;
      const exitJob = animateSlot(ghost, {
        enter: false,
        duration: op.exitDuration,
        delay: 0,
        blur: cfg.blur,
        dy: cfg.dy,
        easing: cfg.exitEasing,
        onDone: () => {
          ghost.style.opacity = "0";
          ghost.remove();
        },
      });
      const enterJob = animateSlot(wrapper, {
        enter: true,
        duration: op.enterDuration,
        delay: op.enterDelay,
        blur: cfg.blur,
        dy: cfg.dy,
        easing: cfg.enterEasing,
        onDone: () => {
          wrapper.style.opacity = "";
        },
      });
      const heightJob = animateHeight(host, beforeHeight, afterHeight, {
        duration: cfg.heightDuration,
        easing: cfg.heightEasing,
        bleed,
      });
      activeAnimations.push(exitJob.animation, enterJob.animation);
      if (heightJob.animation) activeAnimations.push(heightJob.animation);
      tasks.push(
        Promise.all([exitJob.finished, enterJob.finished, heightJob.finished]).then(() => {
          ghost.remove();
          if (wrapper.parentNode === host) {
            if (wrapper.firstElementChild && offsetTop <= 0.5) {
              wrapper.firstElementChild.style.marginTop = "";
            }
            host.replaceChildren(...Array.from(wrapper.childNodes));
          }
        })
      );
    } else if (op.kind === "exit") {
      const host = op.from.element;
      const beforeHeight = host.getBoundingClientRect().height;
      const offsetTop = measureContentOffsetTop(host);
      const ghost = makeGhost(host, doc, offsetTop);
      const cs = win.getComputedStyle(host);
      const prevPos = host.style.position;
      const prevDisplay = host.style.display;
      if (cs.position === "static") host.style.position = "relative";
      if (cs.display === "block") host.style.display = "flow-root";
      restoredStyles.push([host, prevPos, prevDisplay]);
      host.replaceChildren(ghost);
      ghosts.push(ghost);
      const exitJob = animateSlot(ghost, {
        enter: false,
        duration: op.exitDuration,
        delay: 0,
        blur: cfg.blur,
        dy: cfg.dy,
        easing: cfg.exitEasing,
        onDone: () => {
          ghost.style.opacity = "0";
          ghost.remove();
        },
      });
      const heightJob = animateHeight(host, beforeHeight, 0, {
        duration: cfg.heightDuration,
        easing: cfg.heightEasing,
        bleed,
      });
      activeAnimations.push(exitJob.animation);
      if (heightJob.animation) activeAnimations.push(heightJob.animation);
      tasks.push(
        Promise.all([exitJob.finished, heightJob.finished]).then(() => {
          ghost.remove();
        })
      );
    }
  }
  await Promise.all(tasks);
  for (const [el, prevPos, prevDisplay] of restoredStyles) {
    el.style.position = prevPos;
    el.style.display = prevDisplay;
  }
  return { plan, instant: false };
}
const NON_HTML_EXT = /\.(?:pdf|txt|json|xml|md|zip|gz|br|zst|png|jpe?g|webp|avif|svg|ico|woff2?|mp4|mov)$/i;
function shouldInterceptLink(anchor, event, win = globalThis.window) {
  if (!anchor || event.defaultPrevented) return false;
  if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return false;
  if (anchor.hasAttribute("download") || anchor.getAttribute("data-morph") === "off") return false;
  const target = anchor.getAttribute("target");
  if (target && target !== "_self") return false;
  const rawHref = anchor.getAttribute("href");
  if (!rawHref || rawHref.startsWith("#")) return false;
  let url;
  try {
    url = new URL(anchor.href, win.location.href);
  } catch {
    return false;
  }
  if (url.origin !== win.location.origin) return false;
  if (url.pathname === win.location.pathname && url.search === win.location.search) return false;
  if (NON_HTML_EXT.test(url.pathname)) return false;
  return true;
}
async function syncHead(currentDoc, incomingDoc) {
  if (incomingDoc.title) currentDoc.title = incomingDoc.title;
  const nextLang = incomingDoc.documentElement.getAttribute("lang");
  if (nextLang) currentDoc.documentElement.setAttribute("lang", nextLang);
  const curLinks = new Set(
    Array.from(currentDoc.querySelectorAll('link[rel="stylesheet"]')).map((l) => l.getAttribute("href"))
  );
  const loadPromises = [];
  for (const link of Array.from(incomingDoc.querySelectorAll('link[rel="stylesheet"]'))) {
    const href = link.getAttribute("href");
    if (!href || curLinks.has(href)) continue;
    const clone = currentDoc.createElement("link");
    clone.rel = "stylesheet";
    clone.href = href;
    loadPromises.push(
      new Promise((resolve) => {
        clone.addEventListener("load", resolve, { once: true });
        clone.addEventListener("error", resolve, { once: true });
      })
    );
    currentDoc.head.appendChild(clone);
  }
  if (loadPromises.length) await Promise.all(loadPromises);
  const incomingStyles = Array.from(incomingDoc.head.querySelectorAll("style")).map((s) => s.textContent || "");
  const currentStyles = Array.from(currentDoc.head.querySelectorAll("style"));
  const sameStyles =
    incomingStyles.length === currentStyles.length &&
    incomingStyles.every((css, i) => (currentStyles[i].textContent || "") === css);
  if (!sameStyles) {
    for (const s of currentStyles) s.remove();
    for (const css of incomingStyles) {
      const styleEl = currentDoc.createElement("style");
      styleEl.textContent = css;
      currentDoc.head.appendChild(styleEl);
    }
  }
}
function attachMorphRouter(options = {}) {
  const cfg = { ...DEFAULT_MORPH_OPTIONS, ...options };
  const win = cfg.window || globalThis.window;
  const doc = win.document;
  let controller = null;
  let generation = 0;
  async function navigate(href, { pushState = true, scrollTop = true } = {}) {
    const gen = ++generation;
    if (controller) controller.abort();
    controller = new AbortController();
    const { signal } = controller;
    try {
      const response = await win.fetch(href, {
        headers: { Accept: "text/html" },
        credentials: "same-origin",
        signal,
      });
      if (!response.ok) {
        win.location.assign(href);
        return;
      }
      const contentType = response.headers.get("content-type") || "";
      if (!contentType.includes("text/html")) {
        win.location.assign(href);
        return;
      }
      const html = await response.text();
      if (gen !== generation || signal.aborted) return;
      const parsed = new win.DOMParser().parseFromString(html, "text/html");
      await syncHead(doc, parsed);
      if (gen !== generation || signal.aborted) return;
      if (pushState) {
        win.history.pushState({ morph: true }, "", response.url || href);
      }
      if (scrollTop) {
        const hash = new URL(href, win.location.href).hash;
        if (!hash) win.scrollTo({ top: 0, behavior: "instant" });
      }
      await morphDocument(doc, parsed, { ...cfg, signal });
      if (gen !== generation || signal.aborted) return;
      const hash = new URL(href, win.location.href).hash;
      if (hash) {
        const target = doc.getElementById(hash.slice(1));
        if (target) target.scrollIntoView();
      }
      const main = doc.querySelector("main");
      if (main && typeof cfg.onNavigate === "function") {
        cfg.onNavigate({ url: response.url || href, main });
      }
    } catch (err) {
      if (err && err.name === "AbortError") return;
      win.location.assign(href);
    }
  }
  function onClick(event) {
    const anchor = event.target?.closest?.("a[href]");
    if (!shouldInterceptLink(anchor, event, win)) return;
    event.preventDefault();
    navigate(anchor.href, { pushState: true, scrollTop: true });
  }
  function onPopState() {
    navigate(win.location.href, { pushState: false, scrollTop: false });
  }
  doc.addEventListener("click", onClick);
  win.addEventListener("popstate", onPopState);
  return {
    navigate,
    detach() {
      if (controller) controller.abort();
      doc.removeEventListener("click", onClick);
      win.removeEventListener("popstate", onPopState);
    },
  };
}
if (typeof window !== "undefined" && typeof document !== "undefined") {
  window.EsperluetteMorph = Object.freeze({
    DEFAULT_MORPH_OPTIONS,
    collectSlots,
    diffSlots,
    morphDocument,
    prefersInstantSwap,
    attachMorphRouter,
  });
  if (!document.documentElement.hasAttribute("data-morph-manual")) {
    attachMorphRouter();
  }
}
})();
