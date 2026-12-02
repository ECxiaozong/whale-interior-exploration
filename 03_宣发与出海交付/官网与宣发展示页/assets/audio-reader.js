// file URLs cannot fetch adjacent Ogg files in Chromium. Load the same Opus
// bytes through a classic script on demand. HTTP hosts serve the original Ogg.
(() => {
  const pending = new Map();
  window.receiveOpus = (name, encoded) => {
    const request = pending.get(name);
    if (request)
      request.resolve(
        Uint8Array.from(atob(encoded), (c) => c.charCodeAt(0)).buffer,
      );
  };
  window.readOpus = async (name) => {
    if (!/^[a-z0-9_]+$/.test(name)) throw Error('Unknown audio file');
    if (location.protocol !== 'file:') {
      const directory = name === '07_morning_shore_epilogue' ? 'assets/audio/' : 'assets/requiem/audio/';
      const response = await fetch(directory + name + '.ogg');
      if (!response.ok) throw Error(response.statusText);
      return response.arrayBuffer();
    }
    if (!pending.has(name)) {
      const script = document.createElement('script');
      const request = {};
      request.bytes = new Promise((resolve, reject) => {
        request.resolve = resolve;
        script.onerror = () => reject(Error('Audio file unavailable'));
        script.src = 'assets/local-audio/' + name + '.js';
      }).finally(() => {
        script.remove();
        pending.delete(name);
      });
      pending.set(name, request);
      document.head.append(script);
    }
    return (await pending.get(name).bytes).slice(0);
  };
})();
