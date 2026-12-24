/* Startup state is truthful and never displays raw engine errors. */
(() => {
  const $ = id => document.getElementById(id);
  const phase = $("boot-phase");
  const fallback = $("boot-fallback");
  const reload = $("boot-reload");
  let finished = false;
  function revealPhase(message) {
    phase.textContent = message;
    phase.classList?.remove("quiet");
  }
  function showRetry(failed) {
    if (finished || !$("loading")) return;
    if (failed) {
      revealPhase("EduFlow could not start.");
      fallback.textContent = "Check your connection and try again.";
      $("loading").classList?.add("boot-failed");
    } else {
      revealPhase("Still connecting…");
    }
    fallback.hidden = false;
    reload.hidden = false;
  }
  reload.addEventListener("click", () => window.location.reload());
  const slowTimer = window.setTimeout(() => {
    if (!finished && $("loading")) revealPhase("Still connecting…");
  }, 5000);
  const retryTimer = window.setTimeout(() => showRetry(false), 15000);
  function clearTimers() {
    window.clearTimeout(slowTimer);
    window.clearTimeout(retryTimer);
  }
  window.eduflowBoot = {
    initializing: () => {}, // No pretend progress stages.
    fail: () => { clearTimers(); showRetry(true); },
    complete: () => {
      if (finished) return;
      finished = true;
      clearTimers();
      const loading = $("loading");
      if (!loading) return;
      if (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches || !loading.classList) {
        loading.remove();
        return;
      }
      loading.classList.add("is-complete");
      window.setTimeout(() => loading.remove(), 180);
    },
  };
})();
