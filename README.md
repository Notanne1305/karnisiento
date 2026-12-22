# KarniSiento

*Kasama mo, syento porsyento.*

KarniSiento is a mobile app for pork shops in the Philippines. It covers the whole routine in one place: receiving stock, pricing it, selling it, and collecting what customers owe.

## Features
- **Inventory:** record stock from live pigs (slaughter, parts, and yield) or from supplier deliveries, with each part tracked as its own lot.
- **Per-batch pricing:** set prices when stock comes in, with market and recent price suggestions and an expected gain for the batch.
- **FIFO sales:** the oldest stock sells first, and mixed-price sales are split into clear lines.
- **Customers and debt:** partial payments, due dates, and a full transaction history for each customer.
- **Reports:** sales, cash collected, receivables, and top products.

## Tech
Flutter, Dart, Provider, Firebase Authentication, Cloud Firestore, Cloudinary.

## Setup
Copy `.env.example` to `.env`, fill in your Firebase and Cloudinary values, then run `flutter pub get` and `flutter run`.
