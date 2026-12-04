# Glovebox

An iPhone app that turns your car's year, make, model and mileage into a maintenance plan. It uses NHTSA's public recall and owner-complaint data for that exact model.

<p>
  <img src="docs/screenshots/garage.png" width="200" alt="Garage with two cars">
  <img src="docs/screenshots/car-detail.png" width="200" alt="A car's plan">
  <img src="docs/screenshots/item-oil.png" width="200" alt="Oil change details">
  <img src="docs/screenshots/owners-report.png" width="200" alt="What owners report">
</p>

## Why

I like keeping my car running as well as possible, so I can keep driving it for as long as I can. The owner's manual gives one generic schedule. Meanwhile, the recall and complaint records for a specific model sit in a government database that almost nobody checks. Glovebox puts the two together and tells you what to do next.

## What it does

- **Sign in.** Accounts stay on the iPhone. Glovebox stores only a salted hash of your password, never the password itself.
- **Add a car, step by step.** Nine short screens:
  1. Year (or decode it from the VIN)
  2. Make
  3. Model (the list comes from NHTSA for that make and year)
  4. Odometer
  5. Fuel, transmission and drivetrain
  6. How you drive
  7. When the oil was last changed
  8. A nickname and notes
  9. Review
- **Get a plan built for that car.** Glovebox fetches the model's safety recalls and owner complaints, then lays out up to 16 services, depending on the engine and drivetrain: oil, tire rotation, brakes, brake fluid, coolant, transmission fluid, filters, spark plugs, battery and more. Each one is due by distance or by date, whichever comes first.
- **See what needs attention.** The plan has three groups: *Needs attention* (overdue and due soon), *No record yet* and *Coming up*. Open recalls are flagged under *Needs attention* and listed in full further down, along with what owners report and the service history.
- **Shorter intervals when they're warranted.**
  - Choosing "tough conditions" switches to severe-service intervals. That means short trips, stop-and-go traffic, very cold winters or hot summers, towing, or gravel roads.
  - When owners of the same model often complain about an area, the services tied to it get the shorter interval too. The app says why. On a 2019 Toyota RAV4, the oil change notes that "owners of the 2019 Toyota RAV4 filed 218 complaints about the engine and cooling with NHTSA".
- **Keep a service history.**
  - Mark any item done with the date, odometer and a note (shop, cost, parts).
  - The monthly walk-around takes one tap: "I did it today".
  - Hide the timing belt if the engine has a chain instead.
  - Mark a recall as fixed or not affected.
  - Update the odometer at any time.
- **Try it without your own car.** "Try a sample car" adds a 2016 Honda Civic with a few past services.

## How it works

### Data

| Source | Used for |
| --- | --- |
| [vPIC](https://vpic.nhtsa.dot.gov/api/) | Models for a make and year; VIN decoding (year, make, model, fuel, transmission, drivetrain) |
| [NHTSA recalls](https://api.nhtsa.gov/recalls/recallsByVehicle?make=toyota&model=rav4&modelYear=2019) | Safety recalls for the year, make and model |
| [NHTSA complaints](https://api.nhtsa.gov/complaints/complaintsByVehicle?make=toyota&model=rav4&modelYear=2019) | Owner complaints, grouped into areas such as engine, transmission and brakes |
| Built-in catalog | Normal and severe-service intervals, based on typical published manufacturer schedules |

All of these are free and need no API key. NHTSA's data is for the U.S. market; most models sold in Canada are sold there too.

### Planning rules

For every service on the car (`MaintenancePlanner.swift`):

1. **Pick the interval.** Use the severe-service interval if the owner drives in tough conditions, or if a related complaint area is *notable* for the model. Notable means it's among the top three areas, with at least 10 complaints and at least 8% of the total.
2. **Work out when it's due.** Count from the last logged service. If it has never been logged:
   - The monthly walk-around is due now. So is an oil change, once the car is past the first interval.
   - Big services (brake fluid, coolant, transmission fluid, spark plugs, timing belt) past their first interval show as *No record yet*. The owner can then check a receipt or ask at the next service instead of paying for work that may already be done.
   - Oil and big services on a car still inside the first interval count from when the car was new (January 1 of its model year).
   - Everything else counts from the day the car was added.
3. **Set the status.**
   - *Overdue*.
   - *Due soon*: within 1,000 km (600 mi) or 30 days.
   - *No record yet*.
   - *Coming up*.
4. **Project a date.** Use whichever comes first: the due date, or the day the car reaches the due odometer at its average distance per month. New cars use a typical 1,300 km a month.
5. **Sort.** Most urgent first, then soonest, then the lowest due odometer.

### Tech

- SwiftUI and SwiftData, iOS 17 and later. Built with Xcode 26, so it picks up Liquid Glass on iOS 26. No third-party dependencies.
- **Passwords:**
  - PBKDF2-HMAC-SHA256 through CommonCrypto, with 600,000 iterations (OWASP's recommendation) and a random 16-byte salt per account.
  - Hashes are compared in constant time.
  - Glovebox only remembers which account is signed in.
- **NHTSA client:** `async`/`await` with `URLSession`. It handles the API's quirks:
  - a model with no records comes back as HTTP 400 with an empty result list
  - recall dates are day-first (`15/07/2020`)
  - booleans arrive as `true` or as `"True"`
  - a complaint lists its components in one comma-separated string, and some component names contain commas themselves
- **Number entry:** a UIKit-backed field groups digits as you type ("148,000"). It accepts digits from any script, so locales with their own numerals work.

### Project structure

```
Glovebox/
  App/              App entry point and the signed-in session
  Auth/             Sign-in and sign-up screen, password hashing
  Models/           SwiftData models (Account, Car, ServiceRecord) and NHTSA data types
  Services/         NHTSA client, maintenance catalog and planner, makes and the sample car
  Screens/          Garage, the add-a-car flow, car details and item sheets
  Theme/            Colors, cards, buttons and the grouped number field
GloveboxTests/      Swift Testing suites
tools/              Script that draws the app icon
docs/screenshots/   Screenshots from the iOS Simulator
```

## Running it

You need Xcode 26 or later.

1. Open `Glovebox.xcodeproj`.
2. Pick an iPhone simulator and press Run (⌘R).
3. Create an account, then tap **Add a car** or **Try a sample car**.

To run it on an iPhone, choose your own team under *Signing & Capabilities*.

## Tests

```bash
xcodebuild test -project Glovebox.xcodeproj -scheme Glovebox -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

There are 33 tests in 4 suites:

- **Password hashing:** published PBKDF2-HMAC-SHA256 test vectors, right and wrong passwords, salts and work factor.
- **Maintenance planner:** severe and complaint-based intervals, every status, the no-record rules, miles and kilometres, projected dates and sort order.
- **NHTSA data:** complaint areas, notable-area thresholds, recall titles, recall dates and VIN decoder fields.
- **Number input and intervals:** digit grouping, other numeral systems and interval wording.

## Screenshots

| Sign in | Create an account | First car | Add a car |
| --- | --- | --- | --- |
| <img src="docs/screenshots/sign-in.png" width="180" alt="Sign in"> | <img src="docs/screenshots/create-account.png" width="180" alt="Create an account"> | <img src="docs/screenshots/empty-garage.png" width="180" alt="Empty garage"> | <img src="docs/screenshots/add-car-year.png" width="180" alt="Pick the year or enter a VIN"> |

| Pick the model | Odometer | Review | Building the plan |
| --- | --- | --- | --- |
| <img src="docs/screenshots/add-car-model.png" width="180" alt="Model list"> | <img src="docs/screenshots/add-car-odometer.png" width="180" alt="Odometer"> | <img src="docs/screenshots/add-car-review.png" width="180" alt="Review"> | <img src="docs/screenshots/building-plan.png" width="180" alt="Building the plan"> |

| Plan ready | Overdue items | Recalls and history | Dark mode |
| --- | --- | --- | --- |
| <img src="docs/screenshots/plan-ready.png" width="180" alt="Plan ready"> | <img src="docs/screenshots/sample-car.png" width="180" alt="Sample car with overdue items"> | <img src="docs/screenshots/recalls.png" width="180" alt="Recalls and service history"> | <img src="docs/screenshots/dark-mode.png" width="180" alt="Dark mode"> |

## Limits

- NHTSA data is per year, make and model, not per VIN, so a listed recall may not apply to a particular car. The app says so, and the owner can mark a recall as fixed or not affected.
- Intervals are typical values, not each manufacturer's exact schedule. The owner's manual comes first.
- Accounts and data live on one iPhone, with no sync.
- Recalls come from NHTSA (U.S.), not Transport Canada.

## How it was built

Glovebox was built with [Claude Code](https://claude.com/claude-code) as an AI pair programmer:

1. Plan the features and data sources.
2. Write the app.
3. Test every flow in the iOS Simulator and fix what didn't feel right. That included a log form that opened below the fold, an odometer field that dropped fast keystrokes, and a recall count that showed 0 while still loading.
4. Write the unit tests.
