# Cambio

Cambio is a "feel the price" currency converter for travellers. Instead of exact figures it
shows a scrolling list of round price tags and banknotes in the foreign currency next to
their rough value at home (whole numbers only, no cents), plus a small calculator for
anything outside the list.

## Run

```bash
flutter pub get
flutter run            # Android or iOS
flutter test
```

## Note

The exchange rate is a **placeholder** (1 CAD = 110 JPY), hard-coded in
`lib/data/currencies.dart`. Live rates come later.
