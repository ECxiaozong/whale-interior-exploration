// Classic scripts can read adjacent audio on file:// as well as on HTTP.
(() => {
  const pending = new Map();
  window.receiveOpus = (name, encoded) => {
    pending.get(name)?.resolve(Uint8Array.from(atob(encoded), c => c.charCodeAt(0)).buffer);
  };
  window.readOpus = async name => {
    if (!/^[a-z0-9_]+$/.test(name)) throw Error('Unknown audio file');
    if (!pending.has(name)) {
      const script = document.createElement('script');
      const request = {};
      request.bytes = new Promise((resolve, reject) => {
        request.resolve = resolve;
        script.onerror = () => reject(Error('Audio file unavailable: ' + name));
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
