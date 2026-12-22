# CDEBite Data Platform

## Bringing the business’s data together

A food delivery order creates a trail of records. A customer opens the app, views a restaurant, adds an item, and places an order. The restaurant prepares it. A courier picks it up and sends location pings along the way. A payment may be retried. A promotion may reduce the price, a restaurant contract may set a commission, and a support ticket may later record a refund.

For CDEBite, these facts live in different places: PostgreSQL, date-partitioned Parquet files in Amazon S3, and four Google Sheets. Each source describes part of the same business, but none provides a complete view of an order.

This project builds a data platform to bring those records together. It creates a repeatable path from source data to models that can help CDEBite understand order economics, delivery performance, customer behaviour, promotions, and data quality.

## The business problem

CDEBite operates across Lisbon, Porto, Braga, and Coimbra. As order volume grows, fragmented data makes it hard for teams to answer questions that affect daily decisions.

### Order profitability is unclear

The amount a customer pays is not necessarily the amount CDEBite earns. An order may involve a discount, a restaurant commission, one or more payment attempts, courier labour, and a refund. If a report counts every payment attempt as revenue, uses an outdated commission rate, or deducts a pending refund as if it were approved, the result can be misleading.

Finance needs a consistent order-level view that brings these components together and shows where cost information is missing.

### Delivery delays are difficult to explain

An order’s timestamps show when it was placed, prepared, picked up, and delivered. GPS pings show where the courier was during the trip. Shift records show when a courier was expected to work.

When these sources are analysed separately, it is difficult to tell whether a delivery took longer during restaurant preparation, after pickup, or because the available courier and shift records do not line up.

Operations needs these records connected at the order and courier level, with gaps clearly identified.

### Marketing performance is hard to verify

A promo code can be associated with a campaign, a discount, a minimum order value, a date range, and a target city. App events can show whether a customer browsed, began checkout, and placed an order.

Marketing needs to understand which promotions are associated with orders, whether they were used in the intended city, and where customers leave the app journey.

### Data quality issues create reconciliation work

The sources do not share one consistent format. Spreadsheets may contain naming or formatting variations, contracts change over time, payment attempts are retried, GPS pings can be repeated, and event files can arrive in date partitions.

Without shared rules for cleaning, joining, and validating these records, different teams can produce different answers to the same question.

## Recommended solution

We recommend a layered data platform with four responsibilities:

1. **Extract and preserve source records.** Python connectors read each source and write raw Parquet files with extraction metadata. Keeping source copies gives the team a traceable starting point when a model or report needs investigation.
2. **Load the raw data to cloud object storage.** The intended production landing zone is an S3 bucket in the personal AWS account. This provides one durable place for source extracts before transformation.
3. **Transform and model the data in a warehouse.** dbt standardizes records, joins related entities, applies business rules, and builds models for analytics. DuckDB is being used as the local development warehouse; Amazon Redshift is the intended cloud warehouse.
4. **Orchestrate the workflow.** Apache Airflow runs extraction and transformation tasks in order, so the workflow can be triggered, monitored, and repeated consistently.

This design separates source collection from business interpretation. Raw data remains available for reprocessing, dbt contains the transformation logic, the warehouse serves analytics, and Airflow coordinates the work.

The cloud version of this design is still being completed. The current pipeline runs locally with Parquet and DuckDB. The personal AWS account is awaiting billing verification; its S3 landing zone and Redshift warehouse have not yet been deployed.

## How the platform addresses the business questions

| Business question | Platform approach | Current model or coverage |
|---|---|---|
| What did an order earn after discounts, commissions, payment retries, courier labour, and refunds? | Combine orders with summarized payments, items, contract rates, courier shift estimates, and refund tickets. Keep payment and cost coverage visible. | `fct_order_profitability` |
| Where are delivery records incomplete or slow? | Join order lifecycle timestamps to courier GPS summaries and expose missing GPS or timing information. | `fct_delivery_performance` |
| Which customers progress through the app funnel? | Connect app events to orders and compare event counts and sequence. | `fct_app_sessions` |
| Are promo codes used in their intended market? | Match orders to campaigns by promo code, effective date, and target city; treat campaigns for all cities separately. | `int_order_promo_attribution` and profitability mart |
| Are source records dependable enough for reporting? | Test model keys and relationships, deduplicate repeated GPS identifiers, summarize payment attempts, and record unmatched or incomplete coverage. | dbt data tests and status fields in the models |

These models make the underlying logic visible. For example, a report can distinguish an order with a matched courier shift from an order whose labour cost is unavailable, rather than silently treating missing cost as zero.

## Architecture

The diagram shows both the working local pipeline and the planned cloud destination. Solid lines represent the implemented local flow; dashed lines represent cloud deployment work that remains.

```mermaid
flowchart LR
    PG[Supabase PostgreSQL]
    S3SRC[CDE source S3<br/>partitioned Parquet]
    GS[Google Sheets]

    PY[Python extractors]
    RAW[Local raw Parquet]
    AF[Apache Airflow]
    DBT[dbt models]
    DUCK[DuckDB<br/>local warehouse]

    ACTIONS[GitHub Actions]
    GHCR[GitHub Container Registry]

    TF[Terraform]
    S3DEST[Personal AWS S3<br/>planned]
    RS[Amazon Redshift<br/>planned]

    PG --> PY
    S3SRC --> PY
    GS --> PY
    PY --> RAW
    RAW --> DBT
    DBT --> DUCK

    AF -. orchestrates .-> PY
    AF -. runs .-> DBT

    ACTIONS --> GHCR
    TF -. planned provisioning .-> S3DEST
    TF -. planned provisioning .-> RS
```

## Data sources

The project combines eleven entities from three source systems.

| Source | Entities | Local extraction |
|---|---|---|
| Supabase PostgreSQL | couriers, order_items, orders, payments, restaurants, users | Parquet files under `data/raw/postgres/` |
| CDE Amazon S3 | app_events, driver_gps_pings | 62 date-partitioned Parquet objects copied under `data/raw/s3/` |
| Google Sheets | courier shifts, marketing promos, restaurant commission contracts, support refunds | Parquet files under `data/raw/google_sheets/` |

The extracted PostgreSQL tables contain 150 couriers, 38,754 order items, 15,500 orders, 17,327 payment attempts, 120 restaurants, and 2,000 users.

The four operational spreadsheets contain 3,472 courier shift records, 5 campaign records, 240 restaurant contract records, and 662 support refund records.

PostgreSQL credentials are retrieved from AWS Systems Manager Parameter Store. S3 source files are read from the CDE account. Google Sheets access uses a service-account credential. Credentials are supplied locally and are not stored in the repository.

## From raw records to business models

The raw Parquet files are kept separate from the transformed models. This gives the team a clear boundary: source files represent what was extracted, while dbt models represent standardized and combined data.

The dbt project lives in `cdebite_warehouse/` and currently targets DuckDB for local development. Its models are organized into three logical layers:

### Staging: make source data consistent

Staging models clean up source-level differences, normalize field names, handle whitespace and casing where appropriate, and prepare timestamps and values for later joins.

Examples include `stg_orders`, `stg_payments`, `stg_app_events`, `stg_driver_gps_pings`, and staging models for the four spreadsheet trackers.

### Intermediate: apply shared business rules

Intermediate models summarize or connect records that are awkward to use directly from their source tables. They include payment summaries, order item totals, refund summaries, restaurant commissions, promotion attribution, courier shift matching, and GPS summaries.

This is where the project handles issues such as repeated GPS IDs, payment attempts, contract effective dates, and promotion city targets.

### Marts: prepare data for analysis

Mart models present business-oriented records at a defined grain:

- **`fct_orders`** has one row per order and combines order details with related summaries.
- **`fct_app_sessions`** connects the app funnel to orders.
- **`fct_delivery_performance`** combines delivery timestamps with available courier GPS information.
- **`fct_order_profitability`** brings together order revenue and available cost information, with coverage statuses for missing estimates.

The latest recorded dbt build found 27 models and 23 data tests. DuckDB is the current local warehouse. Amazon Redshift is the planned cloud target and has not yet been configured for the project.

## What the data checks have revealed

The model checks do more than confirm that a query runs. They also show where a business conclusion is well supported and where the data is incomplete.

### Orders and commissions

The order mart contains 15,500 rows for 15,500 unique orders. A first contract join left 501 orders unmatched because some orders fell on the contract end date. Treating that date as inclusive brought contract coverage to 15,500 of 15,500 orders.

This matters because the commission rate should be the rate effective when the order occurred, not simply the latest rate for the restaurant.

### Payments and refunds

There are 15,500 orders. The payment records show 14,402 orders with one successful payment attempt and 1,098 with none; the latter correspond to cancelled orders in the supplied data. Payment retries are summarized so failed attempts are not mistakenly treated as successful revenue.

Support records contain 336 approved refunds totalling 13,592.46 and 326 pending refunds totalling 13,540.63. Pending tickets remain distinguishable from approved refunds so unresolved requests are not treated as finalized adjustments.

### App funnel

The app events include `app_opened`, `restaurant_viewed`, `item_added`, `checkout_started`, and `order_placed`. The session mart contains 15,500 order sessions. There are 15,495 app-open events associated with those sessions, so five orders have no recorded `app_opened` event. The modeled funnel sequence checks found no event-order violations in the supplied records.

This gives Marketing a starting point for funnel analysis while making the missing event coverage visible.

### Courier GPS and labour estimates

The GPS data has 80,073 raw rows and 79,241 unique ping IDs. The 832 repeated IDs differ by receipt time, so repeated delivery of the same ping is not counted as an additional location observation.

Courier labour cost is estimated for 2,332 orders where a courier shift and delivery duration could be matched. There are 13,027 orders without a shift match and 141 with missing delivery duration. The profitability mart records these coverage states instead of implying that labour cost is fully known for every order.

These results suggest two follow-up areas for Operations: confirm that courier IDs and shift times align across systems, and investigate whether missing GPS or shift matches are due to source coverage, join rules, or actual operational gaps. The current data alone does not establish which explanation is correct.

### Promotions

Promotion attribution separates 1,701 orders associated with global campaigns, 681 target-city matches, 1,901 uses outside a campaign’s target city, and 11,217 orders with no promo code.

The city mismatch count is a useful review signal for Marketing. It should be checked against campaign rules and the source data before being interpreted as misuse or campaign failure.

## Recommended business actions

The platform creates a consistent base for analysis. Based on the current data, we recommend that CDEBite:

1. **Use profitability results together with coverage status.** Compare orders only when the relevant payment, commission, refund, and courier cost components are available. Treat incomplete costs as unknown rather than zero.
2. **Review courier shift and order matching.** The current courier labour estimate covers a minority of orders. Confirm that courier identifiers, city values, shift timestamps, and pickup timestamps use compatible definitions before using this estimate for pricing or staffing decisions.
3. **Investigate promotion city mismatches.** Review the 1,901 orders attributed outside a campaign’s target city and confirm whether the campaign rules permit those uses. Separate that review from global campaigns.
4. **Use the app funnel to identify follow-up questions.** Compare event counts at each stage, then investigate whether missing events represent tracking gaps, customer behaviour, or differences between order and session identifiers.
5. **Keep data quality checks close to the models.** Continue testing unique order keys, expected relationships, event ordering, payment summaries, and date-effective contracts so changes in source data are caught before they reach reports.
6. **Preserve reproducibility as the cloud version is built.** Store raw extracts in the personal S3 landing zone, use Terraform for infrastructure, and keep Airflow’s cloud workflow repeatable and monitored.

These actions are recommendations for investigation and measurement. They are not causal claims: the current dataset does not by itself prove why a delivery was late or why a promotion was used outside its target city.

## Why these tools were chosen

- **Python** connects to PostgreSQL, S3, and Google Sheets, allowing each source to be extracted with the appropriate connector.
- **Parquet** is used for raw local extracts because it preserves column types and is efficient for analytical reads.
- **dbt** keeps SQL transformations organized, reviewable, and testable instead of hiding business logic inside a single large script.
- **DuckDB** makes it possible to develop and query the warehouse locally without waiting for Redshift access.
- **Apache Airflow** coordinates the extraction and dbt steps and provides a visible run history.
- **Docker** packages the DAG and code so the local Airflow environment can be rebuilt consistently.
- **GitHub Actions** runs linting and publishes the Docker image to GHCR when code is pushed to `main`.
- **Terraform** describes cloud infrastructure in version-controlled configuration. Its state is stored in the authorized CDE S3 state bucket; that state bucket is separate from the future raw-data landing zone.

## Run the project locally

### Prerequisites

You need Python and `pip`, Docker Engine with Docker Compose, AWS CLI access to the CDE source account, and a Google service account that can read the copied spreadsheets.

### Configure credentials

1. Copy `.env.example` to `.env` and fill in the source bucket, spreadsheet IDs, and settings required by the extractors.
2. Place the Google service-account key at `secrets/google-service-account.json`.
3. Confirm that the AWS CLI `default` profile can access the CDE SSM parameter and source S3 bucket.
4. Keep credentials, raw extracts, local databases, and Terraform state out of Git.

The Python virtual environment controls Python packages. AWS CLI credentials are managed separately through local AWS profiles.

### Install Python dependencies

From the repository root:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

### Run an extractor manually

From the repository root, with the virtual environment active:

```bash
PYTHONPATH=src python -m cdebite_pipeline.extract_postgres
PYTHONPATH=src python -m cdebite_pipeline.extract_s3
PYTHONPATH=src python -m cdebite_pipeline.extract_google_sheets
```

The extracted files are written under `data/raw/`.

### Build dbt models locally

Configure the local dbt profile to use DuckDB, then run:

```bash
cd cdebite_warehouse
dbt build
```

This builds the selected models and runs the configured dbt data tests.

### Start the Airflow pipeline

From the repository root:

```bash
docker compose -f compose.airflow.yaml up -d --build
docker compose -f compose.airflow.yaml ps
```

Open [http://localhost:8080](http://localhost:8080) and sign in with the local Airflow credentials. Find `cdebite_data_platform`, unpause it if necessary, and choose **Trigger DAG**.

The DAG is manually triggered. Starting Docker Compose brings up Airflow but does not start a pipeline run automatically. The source extraction tasks run before the dbt build task.

Stop the local stack with:

```bash
docker compose -f compose.airflow.yaml down
```

## Docker image and CI/CD

`Dockerfile.airflow` packages the Airflow DAG, Python extractor code, and dbt project. `.dockerignore` keeps local credentials, raw data, and generated database files out of the image.

The GitHub Actions workflow lints the Python code and publishes the image to GitHub Container Registry on pushes to `main`. The latest recorded push workflow passed the lint job and GHCR publishing job.

## Terraform and cloud deployment status

Terraform configuration is under `terraform/`. The existing configuration describes an S3 landing bucket with public access blocked, bucket-owner-enforced ownership, versioning, and server-side encryption. Terraform state and its lock file use the authorized CDE-managed S3 backend.

The personal AWS account is awaiting payment verification, so no infrastructure has been applied there. Before deployment, the configuration must use CDE credentials for the remote state backend and a separate personal-account identity for resources Terraform creates. The plan must be reviewed before any apply.

The next cloud stages are to provision the personal S3 landing zone, upload the raw extracts there, provision Amazon Redshift, load the source data into the warehouse, and configure dbt to build against Redshift. The current local pipeline does not yet perform those cloud steps.

## Security and data handling

The repository contains application code and configuration templates. It must not contain AWS access keys, Google service-account keys, `.env`, raw customer data, local DuckDB databases, or Terraform state.

Use local ignored files or AWS-managed secret storage for credentials. Never paste secret values into source files, GitHub, or support messages.

## Project milestones

| Workstream | Status |
|---|---|
| Profile and extract PostgreSQL, S3, and Google Sheets sources | Complete locally |
| Store local raw extracts as Parquet | Complete |
| Build dbt staging, intermediate, and mart models in DuckDB | Complete locally |
| Validate models with dbt data tests | Complete locally |
| Orchestrate extraction and dbt with Airflow | Complete locally |
| Package the Airflow project with Docker | Complete |
| Lint code and publish the image through GitHub Actions to GHCR | Complete |
| Deploy a raw S3 landing zone in the personal AWS account | Pending billing verification |
| Provision Redshift and run dbt against it | Pending |
| Complete the end-to-end cloud pipeline and final presentation | In progress |
