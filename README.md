# CDEBite Data Platform

## Bringing the business’s data together

A food delivery order leaves a trail. A customer opens the app, looks at a restaurant, adds an item and places an order. The restaurant prepares it. A courier picks it up and sends location pings along the way. A payment may be retried, a promotion may reduce the price, a restaurant contract sets a commission, and a support ticket may later record a refund.

For CDEBite, these facts live in different places: a PostgreSQL database, date-partitioned Parquet files in Amazon S3 and four Google Sheets. Each describes part of the business, but none gives a complete view of an order.

This project brings them together. It builds a repeatable path from source data to tables that help CDEBite understand order economics, delivery performance, customer behaviour, promotions and data quality.

## Contents

- [The business problem](#the-business-problem)
- [Our solution](#our-solution)
- [Architecture](#architecture)
- [Data sources](#data-sources)
- [From raw records to business models](#from-raw-records-to-business-models)
- [Answering the business questions](#answering-the-business-questions)
- [What the data shows](#what-the-data-shows)
- [Recommended business actions](#recommended-business-actions)
- [Why these tools](#why-these-tools)
- [Project structure](#project-structure)
- [Setting up and running](#setting-up-and-running)
- [Reliability, security and cost](#reliability-security-and-cost)
- [Limitations and next steps](#limitations-and-next-steps)

## The business problem

CDEBite is an on-demand food delivery platform headquartered in Lisbon, serving Lisbon, Porto, Braga and Coimbra. As order volume grows, fragmented data makes everyday questions hard to answer.

**Order profitability is unclear.** What a customer pays is not what CDEBite earns. There may be a discount, a commission, several payment attempts, courier labour and a refund. A report that counts every payment attempt as revenue, uses an old commission rate or deducts a pending refund will mislead.

**Delivery delays are hard to explain.** Order timestamps show when food was placed, prepared, picked up and delivered. GPS pings show where the courier was. Shift records show who was meant to be working. Looked at separately, they cannot show whether the delay was in the kitchen, on the road or in staffing.

**Marketing performance is hard to verify.** A promo code belongs to a campaign with a discount, dates and a target city. Marketing needs to know which promotions are tied to orders, whether they were used where intended and where customers leave the app journey.

**Data quality creates reconciliation work.** Spreadsheet formats vary, contracts change, payments are retried and GPS pings repeat. Without shared rules, different teams get different answers to the same question.

## Our solution

A layered data platform with five jobs:

1. **Extract** each source with Python and save it as Parquet.
2. **Preserve** the raw files in Amazon S3, so any number can be traced back to its source.
3. **Load** them into Amazon Redshift Serverless.
4. **Transform and test** with dbt, applying one set of business rules.
5. **Orchestrate** the whole run with Apache Airflow.

Collection is kept separate from interpretation: raw data stays available for reprocessing, dbt holds the business logic and Redshift serves analysis.

## Architecture

```mermaid
flowchart LR
    PG[(Supabase PostgreSQL)] --> EX
    S3SRC[(Source S3: events and GPS)] --> EX
    GS[Google Sheets] --> EX

    subgraph AF["Apache Airflow in Docker"]
        EX[Python extractors] --> UP[Upload raw files] --> LD[Load Redshift] --> DBT[dbt build and tests]
    end

    UP --> RAW[(S3 raw)]
    LD --> STAGE[(S3 staging)]
    STAGE -. COPY .-> RS[(Redshift raw_data)]
    DBT -. transforms .-> RS
    RS --> MARTS[Business tables in analytics_dev]

    GH[GitHub Actions] --> GHCR[GitHub Container Registry]
    TF[Terraform] -. provisions .-> RAW
    TF -. provisions .-> RS
```

The three extracts run in parallel. Upload, load and dbt then run in order, each only after the step before has succeeded.

## Data sources

Eleven business entities from three systems, extracted into twelve tables.

| Source | Entities |
|---|---|
| Supabase PostgreSQL | users, restaurants, couriers, orders, order_items, payments |
| Amazon S3 | app_events, driver_gps_pings (62 date-partitioned files) |
| Google Sheets | courier shifts, marketing promos, commission contracts, support refunds |

| Records | Count |
|---|---|
| Orders / order items / payment attempts | 15,500 / 38,754 / 17,327 |
| Users / restaurants / couriers | 2,000 / 120 / 150 |
| Courier shifts / contracts / refunds / campaigns | 3,472 / 240 / 662 / 5 |

## From raw records to business models

The dbt project in `cdebite_warehouse/` has **25 models and 19 data tests** in three layers.

**Staging makes source data consistent.** It trims text, standardises casing, turns blanks into empty values and sets data types.

**Intermediate applies shared business rules.** It summarises payments, items and refunds, applies the commission contract in force on the order date, attributes promotions, matches courier shifts and counts repeated GPS pings once.

**Marts are ready for analysis:**

| Table | What it gives you |
|---|---|
| `fct_orders` | One row per order with its related summaries |
| `fct_app_sessions` | The app funnel connected to orders |
| `fct_delivery_performance` | Delivery timings with available GPS information |
| `fct_order_profitability` | Revenue and available costs, with coverage statuses |

## Answering the business questions

| Question | How the platform helps |
|---|---|
| What did an order contribute? | `fct_order_profitability` combines commission, delivery fee, approved refunds and estimated courier labour |
| Where are deliveries slow or records incomplete? | `fct_delivery_performance` joins order timings to GPS summaries |
| How far do customers get in the app? | `fct_app_sessions` compares funnel events and their order |
| Are promo codes used where intended? | `int_order_promo_attribution` matches code, date and city |
| Can we trust the numbers? | Tests on keys and accepted values, plus status fields for unmatched records |

The profit figure is a **partial contribution**, not accounting profit. Where courier cost cannot be estimated, it is left unknown, never treated as zero.

## What the data shows

These figures come from checks on the supplied data during development.

**Orders and commissions.** The order table has 15,500 rows for 15,500 unique orders. A first contract join missed 501 orders that fell on a contract’s end date. Including that date raised coverage to all 15,500.

**Payments and refunds.** 14,402 orders have one successful payment and 1,098 have none; the latter are the cancelled orders. There are 336 approved refunds totalling 13,592.46 and 326 pending refunds totalling 13,540.63. Pending refunds are kept separate.

**App funnel.** Of 15,500 order sessions, five have no recorded `app_opened` event. No events were found out of sequence.

**GPS.** 80,073 raw rows contain 79,241 unique ping IDs. The 832 repeats differ by receipt time and are not counted as extra locations.

**Courier labour.** Cost could be estimated for only 2,332 orders. 13,027 have no shift match and 141 lack a delivery duration. This is the largest gap in the profitability view.

**Promotions.** 1,701 orders are tied to global campaigns, 681 match the target city, 1,901 fall outside it and 11,217 have no promo code. The mismatches are a signal to review, not proof of misuse.

## Recommended business actions

1. **Fix courier shift matching first.** Confirm that courier IDs, cities and shift times agree across systems. Until then, do not use labour estimates for pricing or staffing.
2. **Read profitability with its coverage status.** Compare like with like, and treat missing costs as unknown.
3. **Review the 1,901 out-of-city promotion uses** against campaign rules.
4. **Clear the pending refunds**, which are about as large as the approved ones.
5. **Follow the app funnel** to find the stage with the biggest drop, then check whether it is customer behaviour or a tracking gap.
6. **Improve data at the source**, replacing hand-typed spreadsheets with validated forms or system records.

These are recommendations for investigation. The data does not by itself show why a delivery was late or why a promotion was used outside its city.

## Why these tools

| Tool | Why |
|---|---|
| Python | Connects to PostgreSQL, S3 and Google Sheets |
| Parquet | Compact files that keep column types |
| Amazon S3 | Durable, low-cost raw storage |
| Redshift Serverless | Cloud warehouse billed by use |
| dbt | Reviewable, testable SQL |
| Apache Airflow | Ordering, retries, scheduling and run history |
| Docker | A repeatable environment |
| GitHub Actions | Lints code and publishes the image to GHCR from `main` |
| Terraform | Cloud infrastructure as version-controlled code |

## Project structure

```text
.
├── dags/                  Airflow pipeline
├── src/cdebite_pipeline/  extract, upload and load scripts
├── cdebite_warehouse/     dbt models and tests
├── terraform/             S3 raw landing bucket
│   └── warehouse/         Redshift, IAM role and network rules
├── .github/workflows/     CI/CD
├── docs/                  supporting material
├── Dockerfile.airflow
└── compose.airflow.yaml
```

## Setting up and running

**You need:** Python, Docker with Compose, Terraform 1.10+, the AWS CLI, a Google service account and two AWS profiles: `default` (source account) and `personal` (your own).

1. Copy `.env.example` to `.env` and fill it in. Also set `REDSHIFT_HOST`, `REDSHIFT_DATABASE`, `REDSHIFT_USER`, `REDSHIFT_PASSWORD`, `REDSHIFT_ROLE_ARN` and `REDSHIFT_AWS_PROFILE`.
2. Save the Google key as `secrets/google-service-account.json`.
3. Create the raw bucket from `terraform/` (`terraform init`, then `apply`). Its state is kept in an S3 bucket in the source account.
4. In `terraform/warehouse/`, run `terraform init` with the backend settings (`bucket`, `key`, `region`, `profile`), then `terraform apply` with `profile`, `raw_bucket`, `my_ip_cidr` and `admin_password`.
5. Add a `redshift` target to the `cdebite_warehouse` profile in `~/.dbt/profiles.yml`.
6. Sign in with `aws login --profile personal`.
7. Start Airflow:

```bash
docker compose -f compose.airflow.yaml up -d --build
```

Open the port set in `compose.airflow.yaml`, switch on `cdebite_data_platform` and trigger it. It is also scheduled daily while Airflow is running.

To build only the warehouse models:

```bash
set -a; source .env; set +a
dbt build --project-dir cdebite_warehouse --target redshift
```

## Reliability, security and cost

- Failed tasks retry twice, five minutes apart, and log an alert. Set `ALERT_WEBHOOK_URL` to send it to Slack.
- Unchanged files are not uploaded to S3 again.
- Each Redshift table is replaced in one transaction, so reruns do not duplicate rows.
- Keys, passwords, `.env` and raw data are not committed. Database credentials come from AWS SSM Parameter Store.
- Redshift accepts connections from one IP address, and daily compute is capped.
- The local Airflow setup is for development and should not be exposed to a network.

## Limitations and next steps

- Extraction and loading are full refreshes. Incremental loading by date partition comes next.
- Files copied from the source S3 bucket do not yet carry a load timestamp.
- Airflow runs on one laptop. A managed service would run the schedule reliably.
- A dashboard on the four business tables would put the answers in front of managers.
