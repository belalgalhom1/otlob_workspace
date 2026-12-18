# Otlob Privacy Policy Pages (Google Play Ready)

This folder contains separate, responsive, self-contained HTML Privacy Policy pages tailored to the actual verified behavior of each Otlob application.

---

## 1. Policy File Locations

| App | Android Package ID | HTML File |
|---|---|---|
| **Index / Hub Page** | All 3 Apps | [`docs/privacy/index.html`](./index.html) |
| **Otlob Customer** (`OTLOB`) | `com.otlobegy.customer` | [`docs/privacy/customer.html`](./customer.html) |
| **Otlob Vendor / Admin** (`Otlob Admin`) | `com.otlobegy.vendor` | [`docs/privacy/vendor.html`](./vendor.html) |
| **Otlob Driver** (`Otlob Driver`) | `com.otlobegy.driver` | [`docs/privacy/driver.html`](./driver.html) |

> All pages are 100% self-contained HTML/CSS with zero external CDN fonts or tracking scripts, mobile-responsive, and print-friendly.

---

## 2. Missing Information to Fill In Before Publishing

Before publishing these pages or pasting their URLs into Google Play Console, search and replace every `[INSERT ...]` placeholder in `index.html`, `customer.html`, `vendor.html`, and `driver.html`:

- `[INSERT LEGAL ENTITY / COMPANY NAME]` — Your registered legal company name (or sole proprietor / operator legal name).
- `[INSERT REGISTERED BUSINESS ADDRESS]` — Your official business/registered street address (city, governorate, Egypt).
- `[INSERT PRIVACY / SUPPORT EMAIL]` — Monitored support/privacy email (e.g., `support@otlob-egy.online` or `privacy@otlob-egy.online`, matching your Google Play Developer profile).
- `[INSERT SUPPORT PHONE NUMBER]` — Your official customer/partner support phone number.
- `[INSERT EFFECTIVE DATE]` and `[INSERT LAST UPDATED DATE]` — Publication date (e.g., `December 17, 2026`).
- `[INSERT SERVER HOSTING COUNTRY / REGION]` — The country/region where your VPS/database is hosted (e.g., AWS region or VPS country).
- `[INSERT PUBLIC ACCOUNT DELETION REQUEST URL]` — A public web URL where users can request account/data deletion outside the app (required by **Google Play Account Deletion Policy** if an app allows account creation; you can host a simple `delete-account.html` page alongside these policies or link to a support form).
- `[INSERT MINIMUM AGE, e.g., 13 or 18]` — Confirm minimum age policy for Customer (typically `13` or `18` under Egyptian law) and Vendor/Driver (`18`).
- `[INSERT RESPONSE TIMEFRAME, e.g., 30 days]` — Your committed SLA for fulfilling data-erasure requests.
- `[INSERT PRIVACY CONTACT / DPO NAME OR REMOVE]` — Name/title of your Privacy Officer / DPO, or remove that bullet if not applicable.

---

## 3. How to Publish with GitHub Pages

Google Play requires a **publicly accessible HTTPS URL** (must load with HTTP `200 OK` without requiring login).

### Option A — Dedicated Public GitHub Repository (Recommended if `otlob_workspace` is Private)
On GitHub Free plans, GitHub Pages only works on **public** repositories. To keep your app source code private while hosting the privacy policies publicly for free:

1. Create a new **public** GitHub repository named **`otlob-privacy`** under your account (`belalgalhom1`).
2. Copy the 4 HTML files (`index.html`, `customer.html`, `vendor.html`, `driver.html`) into the root of `otlob-privacy` and push to `main`.
3. In the `otlob-privacy` repository on GitHub, go to **Settings → Pages**:
   - **Source**: `Deploy from a branch`
   - **Branch**: `main` → Folder: `/ (root)` → click **Save**.
4. Wait ~1–2 minutes for GitHub Pages to deploy with HTTPS enabled.

**Your Public HTTPS URLs (Option A — `otlob-privacy` repo):**
- Hub page: `https://belalgalhom1.github.io/otlob-privacy/`
- **Otlob Customer** (`com.otlobegy.customer`): `https://belalgalhom1.github.io/otlob-privacy/customer.html`
- **Otlob Vendor** (`com.otlobegy.vendor`): `https://belalgalhom1.github.io/otlob-privacy/vendor.html`
- **Otlob Driver** (`com.otlobegy.driver`): `https://belalgalhom1.github.io/otlob-privacy/driver.html`

---

### Option B — Publish Directly from This Repository (`otlob_workspace/docs/`)
*(Requires `otlob_workspace` to be public, OR a GitHub Pro / Team / Enterprise plan for private Pages.)*

1. Push `docs/privacy/` to `main`.
2. In GitHub, open `belalgalhom1/otlob_workspace` → **Settings → Pages**:
   - **Source**: `Deploy from a branch`
   - **Branch**: `main` → Folder: `/docs` → click **Save**.
3. Wait ~1–2 minutes for deployment.

**Your Public HTTPS URLs (Option B — `otlob_workspace/docs/`):**
- Hub page: `https://belalgalhom1.github.io/otlob_workspace/privacy/`
- **Otlob Customer** (`com.otlobegy.customer`): `https://belalgalhom1.github.io/otlob_workspace/privacy/customer.html`
- **Otlob Vendor** (`com.otlobegy.vendor`): `https://belalgalhom1.github.io/otlob_workspace/privacy/vendor.html`
- **Otlob Driver** (`com.otlobegy.driver`): `https://belalgalhom1.github.io/otlob_workspace/privacy/driver.html`

---

### Option C — Custom Domain (Optional)
You can also serve these static HTML files directly under your own domain (for example `https://api.otlob-egy.online/privacy/customer.html` via Nginx, or a `privacy.otlob-egy.online` CNAME pointing to GitHub Pages).

---

## 4. Where to Paste Each URL in Google Play Console

For **each** of the three apps in Google Play Console:
1. Open the app → **Monitor and improve → Policy and programs → App content → Privacy policy**.
2. Paste that app's exact public HTTPS URL (`customer.html`, `vendor.html`, or `driver.html`) and click **Save**.
3. Also update the corresponding `privacyUrl` inside the Otlob Admin Platform Settings (or Legal Documents module) so the in-app links stay synchronized.
