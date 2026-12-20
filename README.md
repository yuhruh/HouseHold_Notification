# Household Tracker

A shared, installable web app (PWA) for bills: expenses, maintenance and taxes, kept in shared
**ledgers** (帳本), one for a home, another for a company or anything else. It started as the
replacement for a family Google Sheet of household expenses, and reminds everyone before things are
due. It also keeps track of household **supplies** (toilet paper, shampoo, drinks…) and says when to
buy more, and of the family's **vehicles**: every fill-up, km/L and what fuel really costs.

**Live:** https://household-tracker.up.railway.app

## Try it

Sign in to the [live app](https://household-tracker.up.railway.app) with the shared demo account, no
sign-up needed:

| Email | Password |
|---|---|
| `demo@example.com` | `JFhKym4aj4Cv` |

It's a sample household with made-up bills, supplies and a car and scooter, separate from any real household. Other
visitors use the same account, so what you see may have been changed. To keep it working for the next
person, account settings, deleting the account or household, invitations, Google and Drive links,
utility logins and photo uploads are locked and marked "Not in the demo"; everything else works.

## Overview

The sheet held years of bills but had no reminders, no phone entry, no photos and no structure for
periods or payment methods. Household Tracker keeps the sheet's shape (✅/❌, Required vs Paid,
totals per type) and adds:

- one daily reminder digest per member, by Web Push, email and an in-app inbox;
- recurring bills that create themselves;
- utility bills that fill themselves in: gas (欣桃天然氣) from the company's site, electricity (台電)
  and water (台水) from their bill emails, each marked paid when the company says so;
- a To Pay list, bill barcode scanning, receipt photos, Expense Analysis charts, a backup of bills,
  the owner's spending and vehicles to the owner's Google Drive, each on its own schedule, and a
  one-time import of the sheet history;
- **Supplies**: what the household keeps in stock, what it paid and where, a predicted run-out date
  for each item and a restock alert in time to buy more, with product barcodes and Taiwan e-invoice
  (發票) QR codes to fill things in;
- **Spending**: everyday spending with no bill (lunch, a haircut), private to whoever adds it, as a
  month calendar and by kind, with Find, a CSV export and an import from CWMoney, which Expense
  Analysis can add to the year beside the bills;
- **Vehicles**: cars and scooters with a fuel log scanned from the gas station's e-invoice, km/L per
  full tank, cost per km, monthly fuel spend and the real price per litre after discounts, with old
  fill-ups imported from a Scooter Helper (機車小幫手) backup and a CSV export.

It runs as one Rails 8 service on Railway with one Postgres database, and supports zh-TW and English.
Desktop browsers and Android (installed PWA) are supported. iPhone is not a supported platform in v1
([ADR 0002](docs/adr/0002-pwa-over-native.md)), though the app opens in Safari and can be added to the
Home Screen.

## Features

**Bills**
- Expense, Maintenance and Tax records: category, title, details, billing period (year + start/end
  month, e.g. Jan. - Feb., Full Year), TWD or USD, amount due and paid, Payable From and due dates,
  paid date, payment method, notes and photos.
- One **Bills** page with three tabs under the title, each with a count:
  - **To Pay**: only what needs doing now (overdue, due in the next 30 days, maintenance coming up
    and no due date), most urgent first, in two or three columns on a computer, with a **Next up**
    line for what comes after;
  - **Coming Up**: bills due after 30 days and recurring bills not created yet, by month, each
    saying when it moves to To Pay;
  - **All**: every record as one compact row, with search and filters (year, month, type, category,
    status including Outstanding, payment method) folded behind a **Filters** button. The filters in
    use show as removable tags.
- Derived status (unpaid, partly paid, paid, overdue) using each viewer's local date.
- A bill's page has two cards, each with its own buttons. **Payment Details** comes first, with
  **Record Payment** (amber; **Mark Done** for maintenance) while the bill isn't paid and **Edit
  Payment** once something is; the bill's own card has **Edit Details**. Snooze, Make This Recurring
  and Delete sit below Photos. Per-user **Remind Me Later**, and a history of every change.
- **Record Payment** is a short form that fits one phone screen, Save Payment included: the bill as a
  summary on top, then **Paid In Full** or **Partly Paid**, prefilled with today and the usual
  payment method. A new card or account can be added from the Payment Method menu (**+ Add New…**,
  also on New Record, Mark Done and Recurring Bills).
- **Card discount** (or bonus) on Record Payment: Amount Due − Card discount = You paid (NT$550 −
  NT$100 = NT$450), and the bill counts as paid in full. Leave it at 0 when there's none. A discount
  can say what **kind** it was (LINE Points, Pi 幣, 全支付…): it fills in the kind used last time with
  that payment method, and **Change** shows the kinds already used. Bills shows "NT$100 off" under
  what was paid. Totals, spending and the export add up what you paid; the export also has
  **Discount** and **Discount Kind** columns, so it imports back as paid in full.
- **Past Records** on a record opens the earlier periods of the same item (same category and details).
- The summary shows Paid per type and currency, and each amount links to the matching records.
- The list is paged: 10, 20 or 50 records per page, or a custom number (remembered on each device).
- **Export These N (CSV)** saves every record the filters match (not just the page shown);
  **Import CSV** sits next to it.
- On a computer the header stays at the top of every page, and so does the top of each view: the
  To Pay / All switch, and on All also the filters, summary, count and column headings, while the
  bills scroll under it. A phone scrolls the page as usual, under the pinned header.

**Fill in a bill**
- New Record → **Fill In From the Bill**: **Scan Barcodes**, **Choose Bill PDF** (on a computer, drop
  the PDF on the card) or **Use a Photo**.
- **Scan Barcodes** reads the three convenience-store barcodes on a Taiwan
  bill (三段式條碼) with the live camera or a photo: deadline and biller code, bill number, and amount.
  The form is filled with the amount, due date, year and category.
- Read on the phone: the browser's `BarcodeDetector` where it supports Code 39 (Android Chrome),
  otherwise ZXing, loaded only then (iPhone, Safari, Firefox). Nothing is uploaded until Save.
- Each ledger is asked once what a biller code means (category, and whether the barcode's deadline
  is the due date or 3 days after it, as on tax bills).
- Before filling, the records are checked: the same bill number means **Already in your records**, and
  a hand-entered record with the same category and period asks whether it's the same bill (saying yes
  stores the bill number on it).
- A **bill PDF** fills in the form from its text, read in the browser: a 中華電信 bill in full (title,
  category, amount due, due date, billing period, account number), other bills by their labels. The
  same bill twice says **Already in your records**, and a bill paid by auto-pay (定期付款) shows a note
  and stays Not Paid Yet until the payment is recorded.
- **Use a Photo**: a photo with the 3 barcodes is read as above; otherwise its text is read on the
  device (Tesseract, `public/vendor/`) like a bill PDF. Only the words leave the device, and numbers
  and dates are always marked "please check".

**Recurring bills**
- Templates (e.g. water / electricity / gas every 2 months, the management fee yearly) generate
  the next unpaid bill ahead of time. Generation catches up after a missed run and never
  duplicates.
- Fixed amounts are filled in. For variable bills the last amount is shown as a hint.
- Changing a template previews every affected unpaid bill (before → after) and applies the changes
  in one transaction.
- A recurring bill's next period shows in To Pay or Coming Up before the daily job creates it, but
  not when an imported bill for the same period is waiting to be linked. Recurring maintenance
  without a due day gets one at the period start.

**Utility bills** (Ledger Settings, each with its own page)
- **Gas (ShinTao Gas)** (owner): one 欣桃天然氣 用戶編號 per ledger. Every working day at 11:30 the app
  checks 欣桃's paid and unpaid bills, adds new gas bills (amount, 限繳日) and marks matching bills
  paid. **Check Now** runs it at once.
- **Electricity (台電)** and **Water (台水)**: whoever receives the company's e-bill emails has Gmail
  forward them to the ledger's **forwarding address** (one per ledger, shared by both companies).
  The bill notice fills in or adds the bill with its amount and 繳費期限; the paid notice marks it
  paid. The first email sets the 電號 / 水號, and mail for any other number is ignored.
- The Electricity / Water page shows the status (Setting up, Waiting, Forwarding works), the latest
  bill and when the next email is expected, then the setup as 3 steps: the owner sends a setup
  email to each person who forwards (it has a **Copy address** link to a public page showing only
  the address), confirms Gmail's forwarding request with **Confirm Forwarding**, and the person adds
  the Gmail filter. A bill email forwarded by hand also works.
- In every case a bill already entered is matched by its period and filled in, never added twice;
  bills already paid are never changed and nothing is deleted. Every email read or ignored is listed
  under Recent activity, and the owner is told when a bill email is a week late.
- A forwarded 台電 / 台水 email is used only with a passing DKIM signature from the company's own
  domain, and is moved to the app mailbox's trash once read. A bill filled in from an email says
  which company it came from, on the bill, its card and its Activity.

**Reminders**
- At most one digest per member a day, at their chosen hour (default 09:00): due soon, due today,
  overdue, Maintenance next-due, and repeating reminders for bills with no due date.
- Channels: Web Push (counted as delivered only when the device confirms it), email through the
  Gmail API, and the in-app inbox.
- **Inbox** (the bell, `/notifications`): two folded cards, **Unread** (its count, the newest title)
  and **Read**. Opening the inbox marks nothing read: a message is read once it's opened (its title
  link), ticked ✓, or by **Mark all as read**. Read ones can be deleted one by one (🗑) or with
  **Delete all read** (asks first); a bottom message offers **Undo**, and `NotificationCleanupJob`
  removes them for good a day later. The bell counts unread ones that aren't deleted.
- The owner gets a daily summary of failed deliveries and can resend them from
  **Settings → Reminder delivery**.
- **Bill paid**: when a utility bill is marked paid automatically, members with it on (owners and
  co-owners by default; **My Account → Notifications**) get an inbox item and a push, or an email
  when push is off or no device confirms it within an hour.
- A red count on **Bills** (header and phone tab bar) shows the unpaid bills due today or earlier.

**Ledgers and accounts**
- Roles: owner, co-owner (edits records) and viewer (read-only). Members join by email invitation.
- Sign in with email + password (email confirmation required) or Google.
- A **ledger** (帳本; `Household` in the code) holds its own records, members, categories and
  settings, and is named by whoever creates it (a home, a company…). One account can belong to
  several ledgers.
- The **ledger menu** at the left of the header is named after the ledger you're in: switch ledgers,
  + New Ledger, Ledger Settings and Members.
- **Your menu** at the right: My Account, Theme (Light / Dark / Auto) and Language switches, Getting
  Started, About This App, Install App and Sign Out. On a phone both menus open as sheets from the
  bottom.
- Under 1550px a **tab bar** holds Bills, Analysis, Spending, Supplies, Vehicles and **New**. New asks **What do you want
  to add?** with three big cards, **Bill**, **Supply** and **Spending**, always in the same places (the one for the
  page you're on is tinted). Under them a light green box, **Other ways to add supplies**, holds
  **Scan barcode**, **Receipt / invoice** and **Restock**. On a phone it is a sheet from the bottom;
  from 640px it is a 520px card (near the bottom on an upright tablet, in the middle of the screen
  from 1024px). It closes on Cancel or a tap outside it. On a wider screen the header's **+ New ▾**
  menu has the same choices in the same words and order, each with its one-line hint: Bill,
  Supply and Spending on top (the current page's in blue), then **Other ways to add supplies**.
- **Tips:** the first time someone reaches a spot, one tip points at it, once (where to add a bill,
  Used 1 on Supplies, Record Payment on an unpaid bill, the total on Expense Analysis, the New
  sheet). **Got it** or a tap anywhere saves it on the account, so it doesn't come back on any device.
  A **?** in the header, beside the bell, walks the page's tips again any time. An empty Bills page
  says how to add the first bill.
- The **ledger home** has one **Bills** card (what's to pay: overdue, due in 30 days, a count of
  what's coming up and the most urgent bills, beside the last 3 bills paid) and, under **Ledger Setup**, Recurring Bills,
  Categories and Payment Methods.
- **My Account**: profile photo, language, time zone (read-only until the pencil, then a dropdown
  grouped by region), reminder time and theme (with the Supplies colours, Earthy or Clear); change email; change the password, or for a
  Google-only account email a link to set one; connect or disconnect Google; leave a ledger;
  notification channels per ledger (Push, email); push devices; and the signed-in devices, folded,
  with **Sign Out All Other Devices**.
- **Ledger Settings** has a menu of its sections at the left on a computer (a list on a phone):
  General, Members, Reminder delivery, Recurring Bills, Categories, Payment Methods, Gas Account,
  Electricity, Water, Google Drive Backup, Activity and Danger zone. Owner-only sections are hidden
  from everyone else.
- The app updates itself and shows a card with the first change. **About This App** (your menu)
  has the version (major.minor.patch), **Check For Updates** and **What's New** (from
  [`web/config/changelog.yml`](web/config/changelog.yml)); it's marked **New** until you open it.
- The activity log shows who did what.
- Account deletion in the app or from a public page, with ownership transfer.
- The owner can **delete all records** (re-authentication and the typed ledger name required),
  optionally keeping the recurring templates.
- English and Traditional Chinese for signed-in and signed-out visitors; the theme is remembered on
  each device.

**Google Drive Backup**
- The owner connects their own Google Drive (the `drive.file` scope, so the app sees only files it
  created). Bills (a CSV named like `Home bills_20261101.csv`, and every new bill photo in one
  folder per year), **My spending** (the owner's own only) and **Vehicles** (every vehicle and
  fill-up, as in Vehicles › Export) each have their own how-often: every day, every week (Sunday),
  every month (the 1st), only on Back Up Now, or off. A daily job around 04:30 Taiwan time backs up
  what's due. **Back Up Now** (everything not off) and **Open Folder** are on the page.
- An empty ledger that connects to a Drive holding an earlier backup can **restore** its bills and
  photos, or start fresh.
- Disconnecting stops the backups (files stay in Drive). It disconnects on ownership transfer, and
  revokes Google's access only when no other ledger uses that Google account.

**Photos**
- **Take Photo** opens the camera straight away on phones and tablets, and **Choose Files** opens the
  photo library or files; both add up, any can be taken out with ✕, then all upload at once.
  Downscaled in the browser, then rotated, stripped of all metadata (including GPS) and saved as
  JPEG on the server.
- Repeats are recognised by a perceptual fingerprint (dHash), both in the browser (tagged
  **Already added**) and on the server, which skips them.
- Served only to the ledger's members ([ADR 0004](docs/adr/0004-storage-volume.md)).

**Expense Analysis**
- Apache ECharts charts: monthly spend by type, the water / electricity / gas trend and billing
  cycles (timeline or against the same period last year), spend by category and by payment method,
  and a box plot of bill amounts.
- Filter by year (or all years), currency and type, and count spending **By Paid Date** or **By
  Billing Period**. **Count** chooses what's counted: **Bills**, **My spending** or **Bills + my
  spending** (remembered per browser; a type filter means bills). My spending is the signed-in
  person's own (Spending tab), never anyone else's, and is purple in every chart.
- The **year card** shows the total (Paid In / My spending in / Spent In 2026) with a bar under it:
  blue for bills, split by kind for my spending, blue and purple for both; the number opens the
  records behind it. Beside it, the same height, **Bills to handle** lists To Pay, Overdue and Coming
  Up with the Bills tabs' own numbers, each opening its list. With my spending counted, **My spending
  by kind** is a third card (a sheet on a phone, from the purple part of the bar). With My spending
  alone there are no bills to handle, and the bill-only charts (utilities, billing cycles, payment
  methods, bill amounts, card discounts) are hidden.
- Clicking a chart element shows the records behind it: period, item with details, paid, paid date
  and payment method (cards on a phone). A bill split across periods shows its share.
- A **Card Discounts In 2026** line under the totals adds up the year's discounts, by kind; tap it to
  see the bills. The water / electricity / gas chart counts the whole bill, so a discount doesn't
  look like a cheap month: those points are hollow rings that say how much came off.
- On a computer the title, filters, count-by switch and Count stay pinned under the header while
  the charts scroll.

**Spending** (`/h/:id/spendings`)
- Everyday spending that has no bill: lunch, coffee, the MRT, a haircut. Each row belongs to the
  person who added it and only they see it (any member, viewers too). Kept in the ledger's currency.
- **Add** (also **New › Spending**) is a short form: **How much** (big, first), **What for**, a
  **kind** (Food, Transport, Shopping, Haircut, Other, each with its colour, or **+ New kind**), the
  **Day**, **Paid with** and an optional **Note** (up to 500 characters: who with, where, why, with a
  live count). The amount is checked as it's typed: a negative, 0 or too large amount, like a Note
  over 500 characters, puts a red line under the field and turns Save off; the server checks the same.
- The month is a **calendar** with each day's total, this month against last, and the month **by
  kind** under it. A tapped day opens its rows (a sheet on a phone, the right column on a computer),
  each with its note's first line; a tapped kind shows only it on the calendar.

**Supplies** (`/h/:id/supplies`)
- Each item has a name, a category, a unit (piece, roll, bottle…) and a whole-number count.
  **Categories are the ledger's own**: every ledger starts with six (Toiletries, Cleaning, Kitchen,
  Food & drink, Health, Other), and owners and co-owners add more, either from the item form (the
  Category list ends with **＋ New category…**, saved with the item) or under **Settings →
  Categories → Supplies**, where they are also renamed, archived (hidden from the form, kept on
  their items) and, when empty, deleted. Other always stays, for an item without a category. A
  category needs a name in one language: one typed on the item form is saved in the language the
  person uses, the other language shows it until its own is added, and Settings tags a category
  that lacks a name in a language someone in the ledger uses. Purchases record the date, how many, the total
  price, the store and an optional expiry date. The price per unit is worked out from the total
  (NT$289 for 12 · NT$24.1/roll), never typed in.
- **Run-out forecast** (`Supplies::Forecast`): purchases and counts form a timeline of known stock,
  and the usage between them gives a rate per day (the last 120 days count). An optional guess ("one
  lasts about N days") counts as 14 days of evidence, so the first numbers aren't wild. From the rate
  the app estimates what's left today ("~2 rolls"), the run-out date and a **buy-by** date (run-out −
  days it takes to buy − 2 days, or 4 while there are fewer than 3 readings). With no guess and no
  readings an item says **Not enough data yet**.
- The page has three tabs, like Bills, each with a count, and opens on **All**:
  - **To Buy** groups what to restock now into **Out Or Buy Now**, **Buy In The Next 7 Days** and
    **Expiring**, each in its own colour (softer in dark mode), with a **Next up** line that opens
    All;
  - **Favorites** lists the items anyone starred, the ones to restock soonest first (on a phone the
    tab is the star and its count). With more than one person starring, **Starred by** (Everyone,
    Me, each name) shows one person's stars;
  - **All** is every item: short cards on a phone (category after the name; count, bar and Total on
    one line; "Runs out" and "Moves to To Buy on …" on one line), a table on a computer (the **Left**
    column is the number alone over the stock bar), with the estimated monthly spend and, on a
    computer, a search box. Items with a forecast come first, the one running out soonest on top,
    then the ones without, fewest left first.

  To Buy and Favorites show their groups and cards in one centred column at every width. After
  **Used 1** the item moves to its new place once its ✓ line goes, counts and headings included.
- **All's filters**, any number at once: **Expiring** (shown only while something is expiring) and
  one chip per category in use, each colour's chips side by side. Several categories show the items
  in any of them, and Expiring keeps only the expiring ones among them. A chosen chip is blue with a
  ✕ and a second tap clears it; chips and the search keep each other. While the list is narrowed,
  **Showing 3 of 10** and **Clear all** take the monthly estimate's place. On a phone the chips fold
  behind a **Filter** button that says how many are on. The filters are remembered on the device,
  per person and ledger, until **Clear all** (a search isn't kept).
- **Category colours:** ten colours, in two palettes, **Earthy** (muted, the default) and **Clear**
  (brighter). Owners and co-owners give each category a colour (Settings → Categories → Supplies →
  Edit) so related ones match; every item shows its category in its colour. The palette is each
  person's own (My Account → Theme, or Settings → Categories → Supplies), and anyone, viewers too,
  can give a category **Your colour**, which only they see.
- **Favorites**: the owner and each co-owner have their own star, in their own colour (the owner
  amber, then teal, violet, rose… in the order people joined), always with an initial so colour is
  never the only cue. The star button is yours: at the top right of an item's card, in front of its
  name in the All table, or **Favorite** beside Edit on its page. A small tag beside it (★ S) is
  someone else's star, and the item's page says **Also starred by** with names. An item is in
  Favorites while anyone has it starred and counts once however many stars it has; taking your own
  star off leaves the others. Everyone in the ledger sees the same stars; a viewer sees whose they
  are but can't star. Archived items can't be starred.
- Every stock bar shows its **Total** over its right end: the most there has been right after a
  restock, never less than the last count ("Total: 25 bottles" on the item's page, "Total: 25" in
  the lists).
- An item's page has the **Stock Forecast** card with **Used 1 bottle** (the item's own unit: Used 1
  roll, Used 1 pack) and **Restock**, **Inventory:** to correct the count, then **Plan a purchase**,
  **Where to buy**, **History** and **Price history**, folded.
- **Used 1** asks first ("Used 1 bottle of Shampoo? Cancel · Yes, save"), so a stray tap records
  nothing. Its **▾** picks 2, 3, 4, 6 or any number, and **Save** records them as one line ("Save:
  used 3 bottles"); more than is left is refused. Once saved, a green ✓ line with **Undo** shows for 8
  seconds right under the buttons tapped, on the card, the row or the item's page. With several
  brands, **Which one did you use?** stays open after a pick, with a ✓ line for it, so a second brand
  is one more pick.
- **Plan a purchase:** type how many you'd buy and the date on the pack, and a timeline says whether
  they'll all be used before they expire. What's in stock is used first (the forecast's run-out
  date), then the new ones at the usual rate. If some would be left, it says how many, with **Buy 12
  anyway** or **Buy 10 instead** (the most used up in time); **Bought them? Restock** opens Restock
  with the number and the date filled in. Nothing is saved until Restock. **Edit item**
  (a dialog on a computer) changes the item's settings and corrects any purchase still in stock;
  **Archive** hides it and stops its alerts. **‹ Back to Supplies** returns to the view the item was
  opened from: the same tab, filters and search (remembered per browser tab). On a phone the star
  and Edit item are two small buttons on the Back line, so the name gets the whole width.
- **History** is one box per purchase: where it came from, a bar of how much is gone ("4 of 24
  bottles used") and every change that took from it or added to it, in words ("Used 1 · 17 bottles
  left", "Used 3" for a lower count, "Restocked 6", "Found 2", "On hand: 5 rolls"). Boxes in stock are
  open, the one in use on top; a used-up box folds to one grey line ("Used up Nov 22"). Counts that
  changed nothing are listed last. Folded, History shows what's left in the box in use and its brand.
- **Fix a Used 1 on the wrong brand**, any time: owners and co-owners tap a Used 1 line in History
  (it has a ›). **Which one did you use?** lists the boxes that had some left that day; Save moves
  the line there and each box's numbers follow, while the item's count stays the same. The newest
  change can also be removed (**Didn't use one: remove this line**).
- **Where to buy** lists every brand bought, cheapest per piece (or unit) first, with how much more
  the others cost ("+NT$0.5 a piece"). Bought at more than one store, it switches between **By
  brand** and **By store** (remembered on the device). Folded, it shows the price range and how many
  brands and stores ("NT$7.0 – 8.6/piece · 4 brands · 2 stores").
- **One item, several brands:** an item (say Shampoo) keeps one count, one usage rate and one
  restock alert for every brand bought as it. A purchase can carry a **Product or brand** (filled in
  by a scan, taken from a receipt line, or typed), which shows in History, Price history, Where to
  buy and the lists' Last bought, and which the All search finds. With two or
  more brands in stock, the lists say how many of each ("2 Lux Shampoo 750ml · 1 Pantene Shampoo
  700ml"), **Used 1 bottle** asks **Which one did you use?** (only the brands that still have some), and the
  item's page has **In stock by brand** with a −1 for each and an Inventory number per brand. The
  total, the run-out date and the alert are still one for the item. The one to use first is the one
  that expires first (tagged **Expires first**), else the one bought first.
- **Batches:** restocking something still in stock keeps each purchase apart by its expiry date
  (**In stock by expiry date**, under the brand when there are several), each with its own −1, the
  one to use first on top. Stock counted before any purchase was logged has its own −1 under **No
  expiry date**, and **Add details** turns it into a purchase from the item's old prices.
- **Packs:** an item counted in packs, boxes or bags can say what was in each pack bought ("Each
  pack has 4 pieces"), per brand, for a price per piece. **Used 1 pack** still takes a whole pack.
- **Bought abroad:** a purchase can be typed in its own currency (JPY, USD, KRW and more), paid by
  card (with a card fee, 1.5% to start) or cash; it is converted once and saved in NT$, and History
  and Price history also show what was paid ("NT$250 (JP¥1,196)"). Only two currency codes and a
  date go to the rate service; without it, the form asks for the NT$ amount.
- **New item** can include **I already bought these** (date, how many, price, store, expiry), so an
  item bought a while ago has a usage rate from the first day. **Also add to Ledger** on any purchase
  creates a paid expense in the 日用品 category.
- **Add**: **New** in the tab bar, or **+ New ▾** in the header on a wide screen, is the place to
  add: **Supply**, then **Other ways to add supplies**: Scan barcode, Receipt / invoice and
  **Restock**, which asks **What did you buy?**, the Buy soon items first.
- **Scanning**, read in the browser (camera, a photo, a pasted screenshot or the typed number):
  - a **product barcode** (EAN-13/JAN, EAN-8, UPC) goes to the item it was saved with (the
    Restock form, product filled in), or is looked up in Open Food / Beauty / Products Facts and,
    for Japanese codes, Yahoo! JAPAN Shopping. A code no database knows opens the New item form
    with a **Product not found** note, and the barcode is remembered once the item is saved. For
    another brand of something already tracked, the New item form offers **It's one of my items**:
    pick the item, and saving the purchase remembers the barcode for it. **Edit** lists an item's
    barcodes with **Remove**; a barcode on an archived item moves to the item it is bought as next.
  - **Edit** also has **Combine another item into this one** and **Delete item**. Combine is for
    items saved one per product: open the item to keep ("Shampoo"), pick another, and that one
    moves in as a brand (purchases, counts, old prices, barcodes and stars come along; the counts
    are added). Delete removes an item
    for good with its history; Ledger expenses stay, and Archive still only hides.
  - **Receipt / invoice** takes a printed **Taiwan e-invoice** (both QR codes of 電子發票證明聯, shown as
    "1 of 2 QR codes read") or up to 10 **invoice PDFs** (發票明細 from a store's email or order page;
    a locked PDF asks for its password). **Review items** lists every item by invoice (quantity,
    unit price, subtotal, an optional expiry date) with a tick box each, to match to an item or add
    as new (name, category, unit; a new category can be made there); choices are remembered per
    store, shipping and handling fees start unticked, and lines that match nothing are tagged **Not
    found**. A line with the name of an item combined into another, or any brand it was bought as,
    goes to that item (**Known brand**). With a line still on "Choose…", nothing is saved and the
    page comes back as it was.
    An invoice can be excluded, or marked **Not a supplies store** so its next receipts start out.
    **Not included** lists duplicates, invoices added before, PDFs with no item list (their total can
    go to the Ledger) and PDFs that couldn't be read. Each invoice can become one Ledger expense.
    Japanese receipts (レシート) have no item QR code and aren't supported.
  - Only the barcode number, the QR text or the PDFs' text leaves the device (with a generic
    User-Agent for lookups); photos and PDF files aren't uploaded.
- **Alerts** (`SupplyAlertsJob`, 09:00 Taipei): one message per person listing what to buy (on the
  buy-by date, or when the count reaches "alert me when only N are left"), what's probably out, and
  what will expire before it's used (7 days ahead in a category marked **Goes off quickly**, which Food & drink and Health are
  to start with, 30 for the rest). Each
  is sent once and resets after a purchase or a higher count. Owners and co-owners get them by
  default (**My Account → Notifications → Supplies low or expiring**): inbox and push, or email when
  push is off or no device confirms it within an hour.
- Everyone in the ledger can see Supplies; owners and co-owners add, edit, archive and star.

**Vehicles** (`/h/:id/vehicles`)
- The ledger's cars and scooters (Brand · Model · Year, and a nickname to tell two apart), each with
  the drawn car or scooter icon. A car's **Body style** (Hatchback, Sedan, SUV, Pickup or RV, in one row you swipe) and a **Color** (None + 10)
  are two separate choices: the picture (`icons/vehicles/<style>_<color>.png`) follows both, and the
  form's tiles and preview change as you tap; a car saved before there was a choice is a hatchback.
  The Vehicles tab, header link and page title show the household's own vehicle: the first car in
  Vehicles order (its style and color), else the first scooter, else the plain hatchback.
  Fuel stays here: it doesn't go into Bills or Expense Analysis.
- **Log a fill-up** by scanning the gas station's Taiwan e-invoice (litres, price, date and the
  discount line are filled in; the parser skips negative lines, so the discount is the item amounts
  minus the invoice total) or by typing it in. Typed, you give only **Paid** and the **odometer**.
  Where is your three most-used stations of the past year as buttons (last time's pressed); 📍 Change
  station, next to the Where label, opens a sheet that searches 中油's stations or sorts them by distance in the browser (your
  location never leaves the phone), or picks another brand (台塑石化, 全國, 福懋, 台亞, 山隆, 北基,
  統一精工, 台糖, Other) and its station's name; the station picked there joins Where as the first
  button (four at most) and brings its own discount: one changed by hand lasts until the station
  changes. Fuel starts on the vehicle's Usual fuel (Edit vehicle, under Brand and Model); tapping
  another asks under the chips, Keep 98 / Back to 95, with a box that makes 98 the vehicle's usual
  fuel on save (not for a scanned fuel or an edit). A "worked out
  for you" card then fills in, each line tagged with its source: the price per litre (中油's list
  price on that day at a 中油 station; elsewhere the price typed there last time, else 中油's, to
  check), the discount (last time's at that station; a 中油 self-service station not used before
  starts at NT$0.8/L gasoline, NT$1.2/L diesel, to check) and the litres: Paid ÷ (price − discount
  per litre), or (Paid + discount) ÷ price for one on the total. With a discount, the price line shows
  the posted price struck through above what a litre cost after it. In the sheet, a brand alone is
  enough ("Use 台亞"); Other needs a name first. ✎ opens a line; a price or
  discount you change stays when the station or fuel changes, and typing the litres off the pump
  works out the price instead. `FillUp#work_out_from_paid` does the same on save without
  JavaScript. Each fill-up keeps its brand, the 中油 station code and where its price came from
  (list, typed, scanned, imported). Date and Paid with (which can add a new payment method) sit on
  one line under the card. Scan or type is remembered on the device; who filled up is you, and
  every new fill-up counts as a full tank (an imported top-up keeps its own).
- **中油's open data** (no key): `FetchFuelPricesJob` stores the weekly list price of 92 / 95 / 98 /
  super diesel by the date it starts (a fill-up takes its own day's price), and
  `FetchCpcStationsJob` keeps the station list (name, place, GPS, self-service). A failed fetch keeps
  what's stored; `bin/rails cpc:fetch` runs both now. With no price stored for its day, Log a
  fill-up asks 中油 on the spot (`FuelPrice.ensure_for`: 3 s / 5 s timeouts, at most once every 10
  minutes, days within the last 8), and says so when 中油 can't be reached; a server starting with
  no prices queues the fetch at once.
- **km/L per full tank** (`Vehicles::Tanks`): the km since the previous full fill-up over every litre
  put in since, so a top-up's litres count in the next full tank. A fill-up marked "I missed one
  before this" starts a new run instead of inventing a number, and a tank 5% under the recent average
  is flagged.
- Each fill-up shows what was really paid per litre after the discount, with ▲ or ▼ against the last
  fill-up of the same fuel and why: the pump price moved, or the discount did.
- **Analysis**: cost per km, fuel spend per month with a bar for each vehicle side by side (a bar
  opens that month on Fill-ups), and what discounts saved, by kind.
- **Fill-ups** lists every fill-up, a year a page (2026, 2025, …), with the years above and under the
  list. Each month folds into one line (how many, litres, average km/L, ⚠ low tanks, the total); click
  it to open the month. This month starts open, Open all opens every month, and after an import they
  all are.
- **Export…** on Fill-ups and Analysis downloads one CSV (with a BOM, so 中文 opens right in Excel):
  the analysis as tables (totals per vehicle, spend per month, km/L per full tank, discounts by kind,
  price per litre), then every fill-up, oldest first, for the vehicles and dates picked. No plates.
- **Import from Scooter Helper (機車小幫手):** choose the app's backup file and say which of your
  vehicles each old one is (a matching plate is picked; an old one nobody has is added as sold).
  Before anything is saved, the check lists repeats (skipped), fill-ups that look like one already
  logged (keep yours, use the file's, or both), odometers going backwards, likely top-ups (over 1.25×
  the median km/L, each with a tick box) and amounts that aren't price × litres (what was paid is
  always kept, as a discount on the total). After importing, a ✓ line has **Undo** for the whole
  import until one of its fill-ups is edited.

**Sheet import**
- Upload the sheet's CSV export, review a preview of new / changed / unchanged / error rows, then
  commit.
- Re-importing the same sheet is harmless (it reports every row unchanged). Every import is kept
  in the import history.

## Scheduled jobs

Solid Queue runs inside Puma; the schedule is in [`web/config/recurring.yml`](web/config/recurring.yml).
Times are Asia/Taipei unless noted. Each heartbeat is a Healthchecks.io check outside Railway, so
it alerts even when the app is down.

| Job | When | What it does | Heartbeat |
|---|---|---|---|
| `SendRemindersJob` | Hourly at :05 | Sends each member's digest at their reminder hour, then queues the owner's failure summary | `REMINDER_HEARTBEAT_URL` (grace 3 h) |
| `OwnerFailureSummaryJob` | After each reminder run, once a day per ledger | One summary of failed deliveries for the owner | `DELIVERY_HEALTH_HEARTBEAT_URL` |
| `ConfirmPushReceiptsJob` | Hourly at :35 | Marks a push no device confirmed within 24 h as failed; emails a Bill paid or Supplies push not confirmed within 1 h | — |
| `GenerateRecurringRecordsJob` | Daily 00:10 | Creates due bills from every template, in the owner's time zone | `GENERATE_HEARTBEAT_URL` (grace 26 h) |
| `SyncGasAccountsJob` | Weekdays 11:30 | Checks each 欣桃 用戶編號, adds new gas bills and marks paid ones | — |
| `PollUtilityMailJob` | Every 5 min | Reads the app's Gmail: Gmail forwarding confirmations and forwarded 台電 / 台水 emails | — |
| `WarnMissingUtilityMailJob` | Daily 09:00 | Tells the owner once per bill when a 台電 / 台水 email is a week late | — |
| `SupplyAlertsJob` | Daily 09:00 | Supplies to buy, probably out or expiring: one inbox item + push per person (email fallback) | — |
| `NotifyBillsPaidJob` | After a utility sync marks bills paid | Bill paid inbox item + push (email fallback) | — |
| `Auth::CleanupJob` | Daily 03:30 | Removes unconfirmed sign-ups older than 7 days, expired sessions and Google handoffs | — |
| `NotificationCleanupJob` | Daily 03:45 | Removes inbox messages deleted over a day ago (until then Undo brings them back) | — |
| `DiskUsageJob` | Daily 03:45 | Checks the Railway volume and alerts (Sentry + `/fail`) at 80% use | `DISK_HEARTBEAT_URL` |
| `BackupJob` | Sundays 04:00 | `pg_dump` to the volume (last 4 kept), plus an encrypted copy emailed off Railway | `BACKUP_HEARTBEAT_URL` (grace 8 days) |
| `ScheduleDriveBackupsJob` | Sundays 04:30 | Queues each connected ledger's Google Drive backup | — |
| `PhotoBackupReminderJob` | 1st of the month 09:00 | Reminds the owner to run `bin/download-photos` | — |
| `FetchFuelPricesJob` | Daily 01:15 | Stores 中油's list prices (they change Mondays and are listed by Sunday) | — |
| `FetchCpcStationsJob` | Mondays 03:00 | Refreshes 中油's station list for the station search | — |
| `clear_solid_queue_finished_jobs` | Hourly at :12 | Clears finished Solid Queue jobs | — |

Errors from requests and jobs go to Sentry.

## Technical highlights

- **Rails 8.1 + Hotwire** (Turbo, Stimulus), importmap, Tailwind v4, Propshaft. No Node build
  except a small script that pins ECharts (`bin/build-echarts`).
- **One Postgres for everything:** Solid Queue, Solid Cache and Solid Cable share the primary
  database. There is no Redis.
- **Household-scoped tenancy:** every page lives under `/h/:household_id/…`. The
  `HouseholdScoped` concern resolves the membership and Pundit policies authorize each action.
- **The user's time zone is the only time zone:** it is detected from the browser at sign-up, and
  every "today", overdue check and reminder hour uses the zone of the person it's for. The
  database stores UTC.
- **Reliable reminder delivery:** claim → dispatch → settle, with unique indexes as locks, so a
  double run never sends twice. Push counts as delivered only after the service worker posts a
  receipt. Failures are surfaced to the owner, never re-sent in a flood.
- **Email without a mail provider:** a custom Action Mailer delivery method calls the Gmail API
  from a dedicated household Gmail account (`lib/delivery_methods/gmail_api.rb`). The same mailbox
  receives forwarded utility emails: each ledger's address is the mailbox plus `+h<id>-<token>`,
  and mail is routed by sender domain to `Utilities::Taipower` or `Utilities::TaiwanWater`, then
  `Utilities::BillSync`, which gas uses too (`records.external_ref` stops a synced bill being
  added twice).
- **No external object storage:** photos live on a Railway Volume through the Active Storage Disk
  service, and are sanitized before they are saved.
- **Backups you can restore:** weekly encrypted `pg_dump` (AES-256, PBKDF2) emailed off Railway,
  monthly photo downloads, and a `backup:restore_drill` task that restores into a scratch database
  and checks every photo file's size and checksum.
- **Bilingual:** zh-TW and English throughout (rails-i18n). Locale order: the user's setting →
  the language cookie → the browser's Accept-Language → zh-TW.
- **Bill barcodes on the device:** Code 39 is read in the browser (`BarcodeDetector`, or a vendored
  ZXing build in `public/vendor/`); the server (`Records::BillBarcode`) is the authority on what the
  three barcodes mean.
- **Invoice PDFs on the device:** pdf.js (`public/vendor/pdfjs-4.10.38/`, with its CJK cmaps) pulls
  each PDF's text pieces and their positions in the browser; `Supplies::InvoicePdfParser` finds the
  invoice number, date, seller and total by pattern and label, and the items from the table under
  the 數量 / 金額 heading (wrapped names join the row they sit beside). `Supplies::ReceiptBatch`
  reviews and saves several invoices in one transaction.
- **Bill PDFs and photos on the device:** a bill PDF's text comes from the same pdf.js reader and
  `Records::BillPdfParser` fills the form (a 中華電信 bill in full, others by their labels); a bill
  photo without barcodes is read by Tesseract in the browser (`public/vendor/`, which is why the CSP
  allows `'wasm-unsafe-eval'`). Only the words are posted.
- **Supplies scanning on the device:** product barcodes and e-invoice QR codes are read the same way
  (`BarcodeDetector` or ZXing, on the live camera or a still photo). `Supplies::EInvoiceParser`
  decodes the two QR codes (Big5, UTF-8 or Base64 item names); `Supplies::BarcodeLookup` checks the
  household's own barcodes, then a 30-day shared cache of public product facts, then the outside
  databases, each with a 3-second timeout that falls back to an empty form.
- **Another app's backup, read safely:** a Scooter Helper backup is a SQLite file from the user's
  phone, so `Vehicles::ScooterHelper::Reader` opens it read-only with `PRAGMA trusted_schema = OFF`,
  reads only its two tables, and treats any SQLite error as an unreadable file. Tests build a made-up
  backup at run time, so no real one is committed.
- **CI** (GitHub Actions, [`.github/workflows/ci.yml`](.github/workflows/ci.yml)): Brakeman,
  bundler-audit, importmap audit, RuboCop, unit/integration tests and system tests. Railway
  deploys `main` automatically.

## Getting started

Requirements: Ruby 3.4.13, PostgreSQL, and libvips (for photo processing). The app lives in `web/`.

```sh
cd web
bin/setup          # installs gems, prepares the database, starts the dev server
bin/dev            # later runs: Rails server + Tailwind watcher on http://localhost:3000
```

In development, email opens in the browser (letter_opener) and heartbeats are no-ops. Google
sign-in, Gmail sending and Web Push need the keys in Rails credentials; see
[docs/M0-SETUP.md](docs/M0-SETUP.md). Two features need more setup:

- **Reading 台電 / 台水 emails** needs the Gmail sender authorized with both `gmail.send` and
  `gmail.modify` (run `bin/rails gmail:authorize` again if it was set up for sending only).
- **Google Drive Backup** needs `GOOGLE_DRIVE_CLIENT_ID`, `GOOGLE_DRIVE_CLIENT_SECRET` (its own
  OAuth client, redirect `/google_drive/callback`) and `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY` /
  `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT` (the refresh token is stored encrypted;
  `bin/rails db:encryption:init` generates them).
- **Japanese product names** (Supplies barcodes starting 45 / 49) need a free Yahoo! JAPAN
  developer Client ID in credentials as `yahoo_japan: client_id:`. Without it those codes use only
  Open Food Facts and the rest.

**Tests**

```sh
bin/rails test           # unit, controller and integration tests
bin/rails test:system    # browser tests (headless Chrome)
bin/ci                   # RuboCop, security scans and tests (CI also runs the system tests)
```

**Useful tasks**

```sh
bin/rails import:dry_run CSV=sheet.csv          # validate a sheet export without saving anything
bin/rails gmail:authorize                       # one-time OAuth for the Gmail sender (send + read forwarded bills)
bin/rails backup:decrypt IN=household-….dump.enc
bin/rails backup:restore_drill IN=household-….dump.enc PHOTOS=household-photos-….tgz
bin/download-photos                             # tar of the photos on the Railway volume (needs the Railway CLI)
```

**Deploy:** push to `main`. Railway builds the Dockerfile, runs migrations and restarts. Railway
setup, environment variables and the manual deploy steps are in [docs/M0-SETUP.md](docs/M0-SETUP.md).

## How to use

The full step-by-step guide, in both languages, is in the app at **Getting Started** (`/guide`).
In short:

1. **Sign up** with email or Google, and create your ledger (or accept an invitation).
2. **Invite people** from the ledger menu → **Members**: choose co-owner or viewer. They get an email with a link.
3. **Set up the lists** from the ledger's page: categories, payment methods and recurring
   templates. Or **Import CSV** on **Bills › All** with the sheet's CSV export.
4. **Connect utilities** (optional), ledger menu → **Ledger Settings**: **Gas Account** with the
   欣桃 用戶編號, and **Electricity** / **Water** where the owner sends the setup email to whoever
   receives 台電's or 台水's e-bills. The owner can also connect **Google Drive Backup** there.
5. **Install the app:** open your menu (your initial, top right) → **Install App** (or Chrome ⋮ →
   Install app on Android).
6. **Turn on notifications:** your menu → **My Account**, tick **Push** and tap **Enable
   notifications**. Choose your reminder time there too. On Android, set Chrome's battery use to
   Unrestricted so pushes arrive on time.
7. **Add bills:** **New → Bill**, and **Fill In From the Bill** to
   fill it from the barcodes, a bill PDF or a photo.
8. **Every day:** check **Bills › To Pay** (and **Coming Up** for later), tap **Record Payment** after
   paying (with a **Card discount** if the card took some off), and add photos for receipts.
   **Expense Analysis** shows where the money goes. Not sure where something is? Tap **?** in the
   header for the page's tips.
9. **Supplies:** **New → Supply** (or scan its barcode), say how many you have, and fill in
   **I already bought these** if you know when. Tap an item's **Used 1** button (**Used 1 bottle**,
   **Used 1 roll**) now and then, or correct the count under **Inventory:**, and tap **Restock** (or
   add the 發票) after shopping. Tapped Used 1 on the wrong brand? Tap that line in the item's
   **History** to move it. The app learns how fast each item goes and sends a restock alert in time.
   Star the things you buy again and again to find them under **Favorites**. Before buying a big
   pack, **Plan a purchase** on the item's page says whether you'll use it up before it expires.
10. **Vehicles:** add your car or scooter, then log each fill-up by scanning the gas station's
   e-invoice. Have years of fill-ups in Scooter Helper? Import its backup on the Vehicles page.
11. **If a reminder fails**, the owner sees it in the daily summary and can resend it from the
   ledger menu → **Ledger Settings → Reminder delivery**.

## Documentation

| Document | What's in it |
|---|---|
| [docs/PRD.md](docs/PRD.md) | Product requirements, business rules, architecture, data model and milestones |
| [docs/TRACKING.md](docs/TRACKING.md) | Milestone progress (M0–M7), exit checks and pending decisions |
| [docs/M0-SETUP.md](docs/M0-SETUP.md) | Railway, Sentry, Gmail API, Google sign-in, backups and the restore drill |
| [docs/NOTIFICATIONS.md](docs/NOTIFICATIONS.md) | Reminder channels, failure handling, getting push to arrive on phones, operator notes |
| [docs/adr/0001-rails-railway.md](docs/adr/0001-rails-railway.md) | Why Rails 8 + Postgres on Railway |
| [docs/adr/0002-pwa-over-native.md](docs/adr/0002-pwa-over-native.md) | Why a PWA instead of native apps |
| [docs/adr/0003-push-spike.md](docs/adr/0003-push-spike.md) | Web Push reliability tests on real Android phones |
| [docs/adr/0004-storage-volume.md](docs/adr/0004-storage-volume.md) | Photos on a Railway Volume, and the path to S3-compatible storage |
| [docs/adr/0005-m0-external-checks.md](docs/adr/0005-m0-external-checks.md) | Results of the outside-service checks X1–X10 |
| [docs/adr/0006-google-drive-backup.md](docs/adr/0006-google-drive-backup.md) | Weekly add-only backup to the owner's Google Drive |
| `/privacy` (in the app) | Privacy policy: what is stored, backups and deletion |
