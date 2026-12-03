# walk-browser.sh: the cases for build-and-prove's browser starter, run by
# node on a fake Playwright. tests/run.sh sources this file after lib.sh and
# runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# fake_playwright <mode>: a repo at $T/app whose node_modules holds a fake
# `playwright`. Its page, on goto, acts by mode: `events` emits one of each
# page event the starter logs or skips, `quiet` emits none, and both then
# close the browser.
fake_playwright() {
  T="$(cd "$(mktemp -d)" && pwd -P)"
  mkdir -p "$T/app/node_modules/playwright"
  export FAKE_PW_MODE="$1"
  cat > "$T/app/node_modules/playwright/index.js" <<'EOF'
const { EventEmitter } = require('node:events');
const mode = process.env.FAKE_PW_MODE;
const msg = (type, text, url) => ({ type: () => type, text: () => text, location: () => ({ url }) });
const res = (status, url) => ({ status: () => status, url: () => url });
const req = (errorText, url) => ({ failure: () => ({ errorText }), url: () => url });
exports.chromium = {
  async launch() {
    const browser = new EventEmitter();
    browser.newContext = async () => {
      const context = new EventEmitter();
      context.clock = { install: async () => {} };
      context.newPage = async () => {
        const page = new EventEmitter();
        page.url = () => 'http://localhost:3000/';
        page.goto = async () => {
          if (mode === 'events') {
            page.emit('console', msg('error', 'boom', 'http://localhost:3000/app.js'));
            page.emit('console', msg('log', 'hi', 'http://localhost:3000/app.js'));
            page.emit('pageerror', new TypeError('x is undefined'));
            page.emit('response', res(200, 'http://localhost:3000/'));
            page.emit('response', res(500, 'http://localhost:3000/api/wishes'));
            page.emit('response', res(404, 'http://localhost:3000/favicon.ico'));
            page.emit('requestfailed', req('net::ERR_ABORTED', 'http://localhost:3000/api/next'));
            page.emit('requestfailed', req('net::ERR_CONNECTION_REFUSED', 'http://localhost:4000/feed'));
          }
          setImmediate(() => browser.emit('disconnected'));
        };
        return page;
      };
      return context;
    };
    return browser;
  },
};
EOF
}

t_walk_browser_logs() {
  # Given
  fake_playwright events
  cd "$T/app"
  export WALK_BROWSER_LOG="$T/walk.log"
  # When
  run node "$here/../../../skills/build-and-prove/scripts/walk-browser.cjs" http://localhost:3000/
  # Then
  eq exit 0 "$code"
  eq log "error: boom · http://localhost:3000/app.js
error: Uncaught TypeError: x is undefined · http://localhost:3000/
request: 500 http://localhost:3000/api/wishes
request: net::ERR_CONNECTION_REFUSED http://localhost:4000/feed" "$(cat "$T/walk.log")"
}

t_walk_browser_clean_page() {
  # Given
  fake_playwright quiet
  cd "$T/app"
  export WALK_BROWSER_LOG="$T/walk.log"
  # When
  run node "$here/../../../skills/build-and-prove/scripts/walk-browser.cjs" http://localhost:3000/
  # Then
  eq exit 0 "$code"
  [ -f "$T/walk.log" ] || eq log "an empty file" "no file"
  eq log "" "$(cat "$T/walk.log")"
}

cases=(
  "logs the page's errors and failed requests|t_walk_browser_logs"
  "leaves an empty log when the page logs nothing|t_walk_browser_clean_page"
)
