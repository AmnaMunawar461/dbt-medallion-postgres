# dbt Medallion Architecture with PostgreSQL

This project implements a medallion architecture (Bronze, Silver, Gold) using dbt and PostgreSQL with TimescaleDB.

## Architecture Overview

### Bronze Layer
The bronze layer contains raw data ingested from source systems with minimal transformations. This layer serves as the landing zone for all incoming data.

### Silver Layer
The silver layer contains cleaned, conformed, and validated data. This is where data quality checks, deduplication, and standardization occur.

### Gold Layer
The gold layer contains business-level aggregates and metrics optimized for reporting and analytics. This is the consumption layer for end users and BI tools.

## Project Structure

```
dbt-medallion-postgres/
├── models/
│   ├── bronze/          # Raw data models
│   ├── silver/          # Cleaned and conformed data models
│   └── gold/            # Business-level aggregates
├── data/                # Seed data files
├── tests/               # Custom data tests
├── macros/              # Custom SQL macros
├── snapshots/           # Snapshot definitions
├── analyses/            # Ad-hoc analyses
├── config/
│   └── hypertables.yml  # Version-controlled hypertable definitions
├── dags/                # Airflow DAGs
│   ├── sync_postgres_codebase.py
│   └── create_hypertables.py
├── devops/
│   └── build.sh         # Build and deployment script
├── dbt_project.yml      # Project configuration
└── packages.yml         # dbt package dependencies
```

## Getting Started

### Prerequisites
- PostgreSQL database with TimescaleDB extension
- Python 3.7+
- dbt-postgres

### Installation

1. Install dbt with PostgreSQL adapter:
```bash
pip install -r requirements.txt
```

2. Configure your profile:
   - Copy `profiles.yml` to `~/.dbt/profiles.yml`
   - Update with your actual database credentials

3. Install dbt packages:
```bash
dbt deps
```

### Running the Project

1. Test your connection:
```bash
dbt debug
```

2. Run all models:
```bash
dbt run
```

3. Run specific layer:
```bash
dbt run --select tag:bronze
dbt run --select tag:silver
dbt run --select tag:gold
```

4. Run tests:
```bash
dbt test
```

5. Generate documentation:
```bash
dbt docs generate
dbt docs serve
```

## TimescaleDB Hypertables (Version Controlled)

### Configuration

All hypertable definitions are version-controlled in `config/hypertables.yml`:

```yaml
hypertables:
  - schema: issue_resolution
    table: issue_detail
    time_column: created_at
    chunk_interval: "1 day"
    description: "Issue tracking with time-series partitioning"
    primary_key:
      - _id
      - created_at
    owner: data-team
```

### Creating Hypertables

#### Via Airflow (Recommended)
```bash
# Trigger the DAG to create all hypertables from config
airflow dags trigger create_hypertables_from_config
```

#### Via dbt Macro
```bash
dbt run-operation create_hypertable --args '{schema_name: "issue_resolution", table_name: "issue_detail"}'
```

### Adding a New Hypertable

1. Add configuration to `config/hypertables.yml`
2. Commit and push changes
3. Trigger the Airflow DAG

**Benefits:**
- ✅ Version controlled (tracked in git)
- ✅ Auditable (know who created what and when)
- ✅ Documented (config serves as documentation)
- ✅ Reproducible (can recreate from config)
- ✅ Reviewable (PRs for new hypertables)

### Audit Trail

The system automatically logs all hypertable operations to `public.hypertable_registry`:

```sql
-- View all registered hypertables
SELECT 
    schema_name,
    table_name,
    chunk_interval,
    created_at,
    created_by,
    git_commit,
    description
FROM public.hypertable_registry
ORDER BY created_at DESC;
```

## CI/CD Pipeline

### Build Script

The `devops/build.sh` script handles:
- Linting Python code
- Building and pushing Docker images
- Detecting model changes
- Triggering n8n webhooks for model execution

### Workflow

1. Developer pushes changes to git
2. CI pipeline runs build.sh
3. Changes detected in models trigger webhooks
4. Airflow DAGs execute models via n8n
5. Results logged and tracked

## Best Practices

1. **Bronze Layer**: Keep transformations minimal, maintain full history
2. **Silver Layer**: Apply business rules, data quality checks, and deduplication
3. **Gold Layer**: Create aggregates and metrics specific to business use cases
4. **Testing**: Add schema tests and custom tests for data quality
5. **Documentation**: Document models, columns, and business logic
6. **Hypertables**: Always define in config/hypertables.yml before creating
7. **Version Control**: Commit all configuration changes

## Resources

- [dbt Documentation](https://docs.getdbt.com/)
- [dbt Best Practices](https://docs.getdbt.com/guides/best-practices)
- [Medallion Architecture](https://www.databricks.com/glossary/medallion-architecture)
- [TimescaleDB Hypertables](https://docs.timescale.com/use-timescale/latest/hypertables/)
