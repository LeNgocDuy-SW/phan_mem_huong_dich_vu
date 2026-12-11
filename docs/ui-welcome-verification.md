# UI welcome and authentication update

GATE: ERROR (the gate itself failed: spawn EPERM).
The Taste Skill Chrome screenshot process also reported `Chrome did not start`.
The browser gate and browser visual/performance checks were not completed.

## Design

Kind: restaurant ordering application; native Flutter adaptation of the installed skill.
Retained the existing Bep Nha cream/oxblood identity rather than replacing it with
the randomly dealt grey palette. Introductory screens use open spacing, larger,
lighter headings, and one primary action. The welcome screen explains choosing
food, sending an order to the kitchen, and tracking progress.

Motion: finite entrance, 150ms hover response, 90ms button press, 220ms form-heading
transition. Reduced-motion settings remove those transitions. Cards lift 2px rather
than 5px. Existing customer, kitchen, inventory and reconciliation flows remain.

The application uses a locally bundled Roboto family (BepSans) with its license,
an explicit exception to the skill's preferred Google Fonts pairings because
external font downloads are unavailable. CanvasKit loads from the local build.
Existing Unsplash photographs remain illustrative remote assets, not photos of
the actual restaurant. Network failures show a typographic dish tile. No suitable
restaurant photographs were available among the skill's bundled photos; unrelated
trade photographs were not substituted. Real restaurant/dish photos can replace
these assets later.

## Verification

- Dart analysis: 11 application/test files, zero findings.
- Seven persistent widget tests pass: welcome navigation, registration password
  mismatch, mocked API login into the actual application, and welcome/login/signup
  layouts at widths 320, 390, 768 and 1440 with reduced motion.
- One temporary render test passes: captures welcome/login/signup at 1440 and 390
  with a real text font. Images are in `.runtime/previews/`.
- Tests run using the installed Flutter engine and SDK compiler directly because
  the standard Flutter command cannot write to the machine-wide SDK cache.
- Web JavaScript compiled with the installed dart2js compiler. Local web shell,
  bootstrap and font assets updated. This is not a claim that standard
  `flutter build web` or the browser gate completed.
- Frontend auth API in widget tests is mocked; no new real accounts or orders
  were created by these tests.

For normal environments: `flutter analyze`, `flutter test`, `flutter build web`.
The font definitions and custom bootstrap are in source so a normal build includes
these changes. Refresh the local web page or sign out to reach welcome.
