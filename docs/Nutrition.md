# Nutrition journal

Choose **Log food** to enter a food by name, copy a package label, look up a product or review foods identified in a photo. Label values are optional. Enable **Show energy in kcal** in Dietary preferences to display the energy field.

## Portions and history

Enter the amount eaten and the amount represented by the label in the same unit. If a food contains 12 g of protein per 100 g, a 50 g portion records 6 g of protein. Choose servings for values stated per serving. A missing field stays unknown. Daily totals and trends show how many foods contributed a value when entries are incomplete. Hydration records the water volume entered by the user.

The food library stores custom foods and meals. Enter each recipe ingredient’s amount for the entire batch, then specify its yield. Logging half a serving of a four-serving recipe records one eighth of each ingredient. Each logged ingredient keeps a snapshot of its food, quantity and recipe name. Editing the library later preserves the meal history. Use **Save breakfast as a meal** or the corresponding meal action to reuse a logged combination.

Meal ideas rotate by day and account for meal categories already logged, eating pattern and selected allergens. Check individual product labels for ingredients and cross-contact. Additional free-text restrictions pause automatic suggestions because the app cannot evaluate them reliably. Logging has no weight-loss or energy-intake targets.

## Product data, privacy and licensing

Online lookup uses Open Food Facts contributors’ data. Exact product records link to their source from the review screen. The database is available under ODbL 1.0 and its individual contents under DbCL 1.0. The application ships without product data or product images. Cached provider records occupy a separate collection in the local backup. [Open Food Facts data](https://world.openfoodfacts.org/data) · [Open Database License](https://opendatacommons.org/licenses/odbl/1-0/) · [Database Contents License](https://opendatacommons.org/licenses/dbcl/1-0/)

Submitting a query, scanning an uncached barcode or refreshing a cached product can make an online request. The request contains the search text or barcode, selected response fields and an application user agent. Open Food Facts receives the device’s IP address. Photo pixels, meal entries, preferences and health data stay outside these requests. Up to 300 recently returned products are searchable offline. Up to 24 successful search responses are also reused for one hour in memory.

Search uses the documented legacy full-text endpoint. Barcode lookup uses API v3.6. The client limits text searches to ten and product reads to fifteen per rolling minute. Server-side IP limits can apply across devices sharing a connection. Review the provider’s registration, user-agent and reuse guidance before distributing a branded or modified build. [Open Food Facts API guide](https://openfoodfacts.github.io/openfoodfacts-server/api/)

## Photo and barcode capture

The photo picker hands the selected image to Vision for local classification. The user reviews the suggested identity, ingredients and portion, then confirms the entry. The classifier cannot measure mass, identify hidden ingredients or determine allergen safety. Large photos are downsampled before classification. The journal stores the confirmed food entry. It discards the image. [Vision image classification](https://developer.apple.com/documentation/vision/vnclassifyimagerequest)

VisionKit supplies the barcode scanner when the device supports it and grants camera access. It reads EAN-8, EAN-13, UPC-E and ITF-14. UPC-E scans are expanded for lookup, while EAN-8 codes retain their original digits. Manual barcode and local food entry are available when the camera is unavailable. [Apple scanning guide](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera)

## Verification

- Eight isolated FitnessCore XCTest cases passed on Windows with Swift 6.4.3 on December 3, 2026. They cover portion and recipe scaling, persistence, invalid quantities, invalid restored data, duplicate identities, day grouping across a daylight-saving change, dietary restrictions, product parsing, barcode expansion and offline caching.
- Read-only requests to Open Food Facts staging returned a product for barcode 3274080005003 and search results for “beans” on December 3, 2026. An offline fixture covers response decoding in the automated suite.
- The full application build status belongs in the project status report. Camera permission, recognition quality, photo memory usage and barcode scanning still require hands-on checks with the target iPhone.
