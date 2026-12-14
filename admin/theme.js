// Runs before the page paints so there is no flash: saved choice, otherwise the device's setting.
try {
  var t = localStorage.getItem('arthiqTheme');
  if (t !== 'light' && t !== 'dark') {
    t = window.matchMedia && window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark';
  }
  document.documentElement.setAttribute('data-theme', t);
} catch (e) {}
