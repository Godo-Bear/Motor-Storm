// Invite links for online rooms. Exposes window.overideOnline to the game (src/app/pages/online_hub.gd).
(() => {
  const code = () => {
    const match = /^[A-Za-z]{4}$/.exec(new URLSearchParams(location.search).get('room') || '');
    return match ? match[0].toUpperCase() : '';
  };
  window.overideOnline = {
    server: () => location.origin.replace(/^http/, 'ws'),
    /** The room code in the link this page was opened with, once. */
    invite() {
      const found = code();
      if (found) history.replaceState(null, '', location.pathname);
      return found;
    },
    /** Shares the link on phones, copies it elsewhere. Returns what happened, for the button. */
    share(room) {
      const url = `${location.origin}${location.pathname}?room=${room}`;
      const phone = navigator.share && matchMedia('(pointer: coarse)').matches;
      if (phone) navigator.share({ title: 'Project Overide', text: `Race me in room ${room}`, url }).catch(() => {});
      else if (navigator.clipboard) navigator.clipboard.writeText(url).catch(() => {});
      else return 'unavailable';
      return phone ? 'shared' : 'copied';
    },
  };
})();
