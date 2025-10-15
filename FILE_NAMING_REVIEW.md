# File Naming Convention Review

## Summary

**Convention Used:** `snake_case` (Python PEP 8 and dbt best practices)
**Status:** Mostly correct with 2 issues fixed

---

## ✅ Well-Named Files

### Python DAGs (`dags/`)
- ✓ `create_hypertables.py` - Creates TimescaleDB hypertables from config
- ✓ `sync_postgres_codebase.py` - Syncs dbt models to Postgres database

### SQL Models (`models/`)
- ✓ `customer_order_details.sql` - Customer order details for WhatsApp bot
- ✓ `product_catalog.sql` - Product catalog denormalized view

### Staging Models (`models/staging/`)
- ✓ `current_delivery_status.sql` - Latest delivery tracking status per order
- ✓ `delivery_dates.sql` - Allowed delivery dates based on city tier
- ✓ `financial_calculations.sql` - Order financial totals and payment breakdowns
- ✓ `item_calculations.sql` - Order line item calculations with discounts

### Configuration Files (`config/`)
- ✓ `hypertables.yml` - TimescaleDB hypertable definitions

### Scripts (`devops/`)
- ✓ `build.sh` - CI/CD build and deployment script

### Documentation
- ✓ `README.md` - Project documentation
- ✓ `PUSH_TO_GITHUB.md` - GitHub setup instructions

---

## ✅ Fixed Issues

### 1. Macros File Renamed

**Before:** `macros/customer_order_details.sql`
- Problem: Named after one specific model but contains general utilities
- Content: Multiple macros for calculations, delivery, payments, dates

**After:** `macros/order_utility_macros.sql` ✓
- Better: Clearly indicates it contains utility functions for orders
- Accurate: Reflects the diverse macro content

**Macros in file:**
- `calc_item_discount()` - Item discount calculations
- `calculate_delivery_window_rounded()` - Delivery time windows
- `get_order_channel()` - Order source classification
- `get_order_pricing_breakdown()` - Pricing components
- `get_payment_breakdown()` - Payment method breakdowns
- `calculate_original_delivery_date()` - Initial delivery date
- `calculate_toggle_delivery_dates()` - Alternative delivery dates

---

## ⚠️ Recommended Action Required

### 2. Improved Example File

**Current:** `models/customer_order_details_improved_example.sql`

**Problem:**
- "improved_example" suggests temporary/demo code
- Contains 335 lines of production-quality code
- Better documented and organized than the original
- Uses best practices (variables, CTEs, caching)

**Improvements Over Original:**
1. Configuration variables at the top
2. Extracted magic numbers to variables
3. Better documentation with section headers
4. Cached repeated calculations (delivery_window)
5. Cleaner CTE organization
6. More maintainable code structure

**Recommended Options:**

#### Option A: Replace Original (Recommended)
```bash
# Backup original
mv models/customer_order_details.sql models/customer_order_details_legacy.sql

# Promote improved version
mv models/customer_order_details_improved_example.sql models/customer_order_details.sql

# Update schema.yml references if needed
```
**Pros:** One canonical version, better code in production
**Cons:** Need to test thoroughly before replacing

#### Option B: Version Number
```bash
mv models/customer_order_details_improved_example.sql models/customer_order_details_v2.sql
```
**Pros:** Clear versioning, both versions available
**Cons:** Confusion about which one to use

#### Option C: Descriptive Suffix
```bash
mv models/customer_order_details_improved_example.sql models/customer_order_details_refactored.sql
```
**Pros:** Indicates this is the refactored version
**Cons:** Still ambiguous which is "production"

---

## Naming Convention Rules

### Python Files
- **Format:** `snake_case.py`
- **Examples:** `create_hypertables.py`, `sync_database.py`
- **Avoid:** `CreateHypertables.py` (PascalCase), `create-hypertables.py` (kebab-case)

### SQL Models
- **Format:** `snake_case.sql`
- **Examples:** `customer_orders.sql`, `product_catalog.sql`
- **Avoid:** `CustomerOrders.sql`, `customer-orders.sql`

### Macros
- **Format:** `descriptive_purpose_macros.sql`
- **Examples:** `order_utility_macros.sql`, `date_helpers.sql`
- **Should describe:** What the macros DO, not which model uses them

### Configuration
- **Format:** `snake_case.yml` or `kebab-case.yml`
- **Examples:** `hypertables.yml`, `dbt_project.yml`

### Scripts
- **Format:** `action_name.sh`
- **Examples:** `build.sh`, `deploy.sh`, `test_ephemeral.sh`

---

## Best Practices

### DO ✓
- Use descriptive names that convey file purpose
- Use `snake_case` for Python and SQL files
- Keep names concise but clear
- Use consistent naming across similar files
- Name files after their primary entity/purpose

### DON'T ✗
- Use vague terms like "improved", "example", "temp", "new"
- Mix naming conventions (camelCase, PascalCase, kebab-case)
- Create overly long file names (> 50 characters)
- Use special characters or spaces
- Name files after their author or date

---

## Decision Required

**Please decide on `customer_order_details_improved_example.sql`:**

1. **Replace original?** (Recommended - it's better code)
2. **Keep as v2?** (If you need both versions)
3. **Keep as separate model?** (If they serve different purposes)

After decision, I can execute the rename and update any references.

