---
title: "Privacy"
description: "What Cambio stores and what it contacts."
---

Cambio is built to know as little about you as possible.

- **No accounts.** You never sign up or log in.
- **No analytics and no ad SDKs.** Nothing tracks what you do in the app.
- **On your device only.** Cambio stores your currency choice and the cached exchange rates on your device, and nowhere else.
- **Two small network requests.** To fetch rates, the app contacts `open.er-api.com` (from [ExchangeRate-API](https://www.exchangerate-api.com)) once a day. When it opens, once a day, and when you tap the version number, the Android app also reads the latest version number from Cambio's website, on GitHub Pages, to tell you when there is an update. In the browser, only the tap does. Those servers see your IP address, like any web request.
- **In the browser too.** The web version works the same way and keeps its data in your browser. The page itself comes from GitHub Pages, which sees your IP address when you open it.
- **Links open in your browser.** Links to Cambio's website, GitHub and straycats.love leave the app and open in your browser.

Questions? Open an issue on [GitHub](https://github.com/david-williston/cambio/issues).
