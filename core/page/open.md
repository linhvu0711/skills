# Serve and open a page

The steps every built page takes to reach the user. The caller holds `<dir>`, the page's folder, and `<page>`, its file name, and gets back the link chat shows. Run all of them after every build of the page. `<here>` is the folder this file sits in, not the working directory.

1. **Serve.** The link is the URL this prints, not `file://`:

   ```bash
   URL=$("<here>/serve.sh" "<dir>" "<page>")
   ```

   Never start `http.server` by hand: a port in use may serve another folder, and the user gets a 404. Take the URL from each run, since the port can change. The script exits with an error: chat gets its error line and the path of the page, and the run stops.

2. **Open** it in the user's own browser: `open "$URL?v=$(date +%s)"` on macOS, `xdg-open "$URL?v=$(date +%s)"` on Linux. The `v` is new each time, so the browser shows the new page, not its cached one. Leave the page open.

3. **Headless host**: `command -v open xdg-open` finds neither, or the open command exits with an error, as `xdg-open` does on a Linux host with no display. There is no browser to leave the page in, so publish the page with the `to-artifact` skill. A later build republishes to the same artifact, so the link stays the same. Chat gets the artifact link in place of the URL. When the open command failed, chat also gets its error line, so the user can fix the browser setup. Publish fails: say why, give the path of the page, stop.
