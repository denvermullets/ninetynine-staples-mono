// Theme helpers for the price-history line charts.
//
// Colours are read off document.documentElement at render time rather than hardcoded, because
// this app has two themes and theme_controller.js swaps them by setting data-theme on <html>
// without firing an event. A MutationObserver on that one attribute is the only notification
// available, so charts rebuild from it - see stats-chart_controller.js for the same pattern.
// Not a controller: eagerLoadControllersFrom only registers *_controller files.

function cssVar(name, fallback) {
  const value = getComputedStyle(document.documentElement).getPropertyValue(name).trim();

  return value || fallback;
}

export function chartInk() {
  return {
    text: cssVar("--color-grey-text", "#859296"),
    grid: cssVar("--color-highlight", "#2e3f49"),
    // foil line
    accent: cssVar("--color-accent-50", "#39db7d"),
    // normal line
    secondary: cssVar("--color-accent-400", "#c6ee52"),
  };
}

// returns the observer so the caller can disconnect it
export function observeTheme(callback) {
  const observer = new MutationObserver(() => callback());
  observer.observe(document.documentElement, { attributeFilter: ["data-theme"] });

  return observer;
}

// vertical crosshair on hover. drawn in the text colour at half strength - the old white at
// 0.3 vanished against the e-ink background
export function crosshairPlugin(color) {
  return {
    id: "verticalLine",
    afterDraw: (chart) => {
      if (!chart.tooltip?._active?.length) return;

      const x = chart.tooltip._active[0].element.x;
      const ctx = chart.ctx;

      ctx.save();
      ctx.beginPath();
      ctx.moveTo(x, chart.scales.y.top);
      ctx.lineTo(x, chart.scales.y.bottom);
      ctx.lineWidth = 1;
      ctx.globalAlpha = 0.5;
      ctx.strokeStyle = color;
      ctx.stroke();
      ctx.restore();
    },
  };
}
