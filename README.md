# Cambio

Cambio is a "feel the price" currency converter for travellers. Instead of exact figures it
shows a scrolling list of round price tags and banknotes in the foreign currency next to
their rough value at home (whole numbers; tap a row for the exact amount), plus a small calculator for
anything outside the list.

## Run

```bash
flutter pub get
flutter run            # Android or iOS
flutter run -d chrome  # in the browser
flutter test
```

## Currencies

Canadian dollar, US dollar, Mexican peso, Colombian peso, Brazilian real, Peruvian sol, euro,
Ethiopian birr, Japanese yen, Vietnamese dong, Chinese yuan, Thai baht, Australian dollar,
Russian ruble and British pound. Tap either currency code in the header (it has a small chevron) to
pick from the list that drops down, sorted by name with the last four used on top; picking the other
side's currency swaps the two, as does the swap button. The pair is remembered (`shared_preferences`).

Every number has its currency's plain sign ($, ¥, €, R$, ₫, ฿, ₽, £); each currency keeps to its own
column, so two that both use `$` can't be mixed up. The yen and the yuan share ¥, so when
they are the pair the yuan is written CN¥. PEN and ETB have no sign, so they stay bare.

Each currency is one `CurrencyInfo` entry in `lib/data/currencies.dart` (name, flag, symbol,
banknotes, price-tag steps, home range, rounding tiers, an approximate offline rate) plus its
note images as `assets/bills/<code>_<value>.webp` (sources in `docs/BILL_SOURCES.md`). Adding a
currency is that entry, its images, adding it to the `currencies` list, and running
`tool/make_flags_font.py` so its flag shows in the browser.

The app's typeface, Nunito (`assets/fonts/Nunito.ttf`, under the OFL), is modified: it had no
baht sign, so `tool/add_baht_sign.py` draws ฿ from its B and the stroke of its $.

## Exchange rates

Rates by [Exchange Rate API](https://www.exchangerate-api.com): the free, no-key open access
endpoint `https://open.er-api.com/v6/latest/CAD`, updated once a day. Its terms require
attribution, which rides at the end of the ticker, after the four currencies used last (`Rates from ExchangeRate-API · 30 Nov`). One call (base CAD)
covers every currency; other pairs are cross rates (e.g. JPY to MXN = JPY per CAD / MXN per
CAD).

Cambio is offline-first and fetches at most once per local calendar day:

- On launch and on resume it shows the saved rates straight away and fetches only if they were
  fetched on an earlier local day. Switching currencies never fetches.
- A failed fetch keeps the saved rates and is not retried until the next launch or resume.
  Pull-to-refresh on the list always fetches.
- Requests time out after 8 seconds. The status line under the header says e.g.
  `1 CAD = 111.8 JPY · ExchangeRate-API, 30 Nov`, adds `· saved 9 hours ago` only when the saved
  rates are from an earlier day, or says `Approximate rate (offline)` when nothing has ever been
  fetched. A saved copy missing any supported currency is ignored.
- With no saved rates and no network it uses each currency's bundled `seedUnitsPerCad`.

The code is in `lib/data/rate_repository.dart` (fetch, cache, calendar-day rule; injectable HTTP
client and clock) and `lib/logic/rate_controller.dart` (a `ChangeNotifier` for the UI).

## Website

The project site ([Hugo](https://gohugo.io) + [PaperMod](https://github.com/adityatelange/hugo-PaperMod), English and Spanish) lives in `site/` and is published to GitHub Pages at https://david-williston.github.io/cambio/. Build it locally with `hugo --source site --minify` (clone with `--recurse-submodules` for the theme).

### Web version

The same app runs in the browser at https://david-williston.github.io/cambio/app/, as a
phone-width column (`lib/ui/phone_column.dart`) with keyboard typing in the calculator.
`.github/workflows/pages.yml` builds it from the newest `vX.Y.Z` tag, never from `main`, and
shows the site's button for it. To publish a release's web version, push the tag together with
the release commit that updates `site/`:

```bash
git push --atomic origin main vX.Y.Z
```

## Versioning and releases

Versions follow [semantic versioning](https://semver.org): `MAJOR.MINOR.PATCH`.
MAJOR is a breaking change, MINOR adds features, PATCH fixes bugs. The version lives in
`pubspec.yaml` as `version: X.Y.Z+N`, where `N` is the build number and goes up with every
release. The app shows it at the bottom of the list ("Cambio 0.1.0 (1)").

Releases are tagged `vX.Y.Z` and published on GitHub with the APK attached. Each release also gets a section on the site's What's new page (`site/content/whats-new.md` and `.es.md`). To build one:

```bash
flutter build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

Release APKs are currently signed with the debug key (there is no upload keystore yet). That
is fine for sideloading, but not for the Play Store.
