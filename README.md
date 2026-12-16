# Retail POS

> A real company project I worked on during my internship.

A point of sale for shops with a barcode scanner, product catalog, shifts, invoices and a fiscal device.

Built in **Android Studio** with **Flutter** and **Dart**: one codebase for Android tablets and desktop. The Android-specific part is written in **Kotlin**.

## Tech stack

- **App:** Flutter, Dart, Provider
- **Data:** Drift (SQLite) for the local database, GetStorage for settings
- **Android:** Kotlin, Gradle (Kotlin DSL), Java 17
- **Integrations:** ERPNext REST API, Datecs fiscal device, printing
- **Testing:** flutter_test

## What I built

This was a team project. These are the parts I built.

### Product filters from ERP attributes

- Filter groups are created from the item attributes in the ERP, so no attribute name is written in the code.
- One tap selects a value and a second tap clears it. Values from different groups are combined.
- Values that would return no products stay visible but disabled, so the layout does not jump.
- On low screens, the filters collapse into a single row that scrolls sideways.
- Attributes are stored in the local SQLite database, with a tested schema migration.

### Variant selector

- The dialog groups buttons by attribute and allows only combinations that exist as real variants.
- Variants can have different numbers of attributes. When only one value is possible, it is selected automatically.
- If the attributes are missing or ambiguous, the dialog falls back to choosing a variant by name.
- The selected variant shows its stock, and the dialog adapts its size to the content and the screen.

### Device status panel

- A read-only panel shows the state of the ERP connection and the fiscal device.
- The fiscal device is never polled separately, because it accepts one connection at a time. Its state comes from the commands the register already sends.
- The panel separates a working connection, an old one, a busy device and a refusal such as missing paper.

### Tests

I wrote unit and widget tests for the filters, the variant selection rules, the dialogs at different screen sizes, and the device status panel.

## Code in this repository

This is an excerpt, not a complete app. It contains only the 15 files that I wrote entirely myself, so it does not build or run on its own.

| Part | Files |
|---|---|
| Variant selection rules | [`variant_choice.dart`](lib/features/product_catalog/model/variant_choice.dart) |
| Reading variant attributes from the ERP | [`variant_attributes.dart`](lib/entities/product/api/variant_attributes.dart) |
| Fiscal device connection state | [`fiscal_link_monitor.dart`](lib/entities/fiscal_device/model/fiscal_link_monitor.dart) |
| Device status panel | [`device_status/`](lib/widgets/device_status) |
| Unit and widget tests | [`test/`](test) |

The comments are in Bulgarian, as in the original project. I changed only the package name, the sample network addresses in the tests and two comments.

The product filters and the variant dialog itself are described above, but their code is not included, because teammates also worked on those files.

## Note

The project belongs to the company and works with an internal ERP. The rest of the code is not published. This repository contains no customer data, access keys or internal addresses.
