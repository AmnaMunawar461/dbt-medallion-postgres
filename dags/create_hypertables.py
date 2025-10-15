"""
DAG to create TimescaleDB hypertables from version-controlled configuration
"""
import os
import yaml
from airflow import DAG
from airflow.operators.python import PythonOperator
from airflow.operators.dummy import DummyOperator
from airflow.providers.postgres.hooks.postgres import PostgresHook
from datetime import datetime
from airflow.utils.dates import days_ago
from airflow.models import Variable

# Path to version-controlled configuration
AIRFLOW_HOME = os.getenv('AIRFLOW_HOME', '')
CONFIG_PATH = os.path.join(AIRFLOW_HOME, 'config', 'hypertables.yml')

def load_hypertable_config():
    """Load hypertable configuration from version-controlled YAML file"""
    if not os.path.exists(CONFIG_PATH):
        raise FileNotFoundError(f"Configuration file not found: {CONFIG_PATH}")
    
    with open(CONFIG_PATH, 'r') as f:
        config = yaml.safe_load(f)
    
    # Filter only active hypertables
    active_hypertables = [h for h in config['hypertables'] if h.get('active', True)]
    
    print(f"Loaded {len(active_hypertables)} active hypertable configurations")
    return active_hypertables

def create_hypertable(**context):
    """
    Create hypertable from version-controlled configuration
    This ensures all hypertable definitions are tracked in git
    """
    config = context['params']['config']
    
    # Log configuration for audit trail
    print("=" * 60)
    print("Creating hypertable from version-controlled config:")
    print(f"  Schema: {config['schema']}")
    print(f"  Table: {config['table']}")
    print(f"  Time Column: {config['time_column']}")
    print(f"  Chunk Interval: {config['chunk_interval']}")
    print(f"  Description: {config['description']}")
    print(f"  Owner: {config['owner']}")
    print(f"  Created Date: {config.get('created_date', 'N/A')}")
    
    # Log retention policy
    if config.get('retention', {}).get('enabled', False):
        print(f"  Retention: {config['retention']['interval']} (schedule: {config['retention'].get('schedule_interval', 'default')})")
    else:
        print(f"  Retention: Disabled (keep forever)")
    
    # Log compression policy
    if config.get('compression', {}).get('enabled', False):
        print(f"  Compression: After {config['compression']['after']}")
    else:
        print(f"  Compression: Disabled")
    print("=" * 60)
    
    # Get database credentials from Variables
    timescale_host = Variable.get("timescale-cnpg-host", default_var="localhost")
    
    # Initialize PostgreSQL hook
    postgres_hook = PostgresHook(postgres_conn_id='postgres_timescale')
    
    # Build SQL
    full_table = f"{config['schema']}.{config['table']}"
    pkey_name = f"{config['table']}_pkey"
    pkey_columns = ', '.join(config['primary_key'])
    
    sql = f"""
        -- Drop existing primary key if exists
        ALTER TABLE {full_table} DROP CONSTRAINT IF EXISTS {pkey_name};
        
        -- Add composite primary key with time column
        ALTER TABLE {full_table} ADD CONSTRAINT {pkey_name} 
        PRIMARY KEY ({pkey_columns});
        
        -- Create hypertable with specified chunk interval
        SELECT create_hypertable(
            '{full_table}', 
            '{config['time_column']}', 
            chunk_time_interval => INTERVAL '{config['chunk_interval']}', 
            migrate_data => TRUE, 
            if_not_exists => TRUE
        );
        
        -- Add metadata as table comment for documentation
        COMMENT ON TABLE {full_table} IS 
        'Hypertable | Chunk: {config['chunk_interval']} | Owner: {config['owner']} | {config['description']}';
    """
    
    try:
        postgres_hook.run(sql)
        print(f"✅ Successfully created/verified hypertable: {full_table}")
        
        # Apply retention policy if configured
        if config.get('retention', {}).get('enabled', False):
            apply_retention_policy(postgres_hook, config)
        
        return {
            'status': 'success',
            'table': full_table,
            'config': config
        }
    except Exception as e:
        print(f"❌ Error creating hypertable {full_table}: {str(e)}")
        raise

def apply_retention_policy(postgres_hook, config):
    """Apply data retention policy to hypertable"""
    full_table = f"{config['schema']}.{config['table']}"
    retention_config = config['retention']
    
    print(f"📅 Applying retention policy to {full_table}")
    print(f"   Interval: {retention_config['interval']}")
    print(f"   Schedule: {retention_config.get('schedule_interval', 'default')}")
    
    retention_sql = f"""
        -- Add retention policy
        SELECT add_retention_policy(
            '{full_table}',
            INTERVAL '{retention_config['interval']}'
            {", schedule_interval => INTERVAL '{}'".format(retention_config['schedule_interval']) if retention_config.get('schedule_interval') else ''}
            , if_not_exists => TRUE
        );
        
        -- Add comment documenting the policy
        COMMENT ON TABLE {full_table} IS 
        CONCAT(
            COALESCE(obj_description('{full_table}'::regclass), ''),
            ' | Retention: {retention_config['interval']}'
        );
    """
    
    try:
        postgres_hook.run(retention_sql)
        print(f"✅ Retention policy applied: Drop data older than {retention_config['interval']}")
    except Exception as e:
        print(f"❌ Error applying retention policy: {str(e)}")
        raise

def validate_config():
    """Validate hypertable configuration before creating"""
    hypertables = load_hypertable_config()
    print(hypertables)
    
    print(f"Validating {len(hypertables)} hypertable configurations...")
    
    for config in hypertables:
        required_fields = ['schema', 'table', 'time_column', 'chunk_interval', 'primary_key']
        for field in required_fields:
            if field not in config:
                raise ValueError(f"Missing required field '{field}' in config for {config.get('table', 'unknown')}")
    
    print("✅ All configurations validated successfully")
    return hypertables

default_args = {
    'owner': 'data-team',
    'start_date': days_ago(1),
    'retries': 1,
}


with DAG(
    'create_hypertables_from_config',
    default_args=default_args,
    schedule_interval=None,  # Manual trigger only
    catchup=False,
    description='Create TimescaleDB hypertables from version-controlled config/hypertables.yml',
    tags=['timescaledb', 'hypertables', 'infrastructure']
) as dag:
    
    start = DummyOperator(task_id='start')
    
    # Validate configuration
    validate = PythonOperator(
        task_id='validate_config',
        python_callable=validate_config,
    )
    
    # Load config and create tasks dynamically
    try:
        hypertables = load_hypertable_config()
        
        hypertable_tasks = []
        for config in hypertables:
            task = PythonOperator(
                task_id=f"create_{config['schema']}_{config['table']}",
                python_callable=create_hypertable,
                params={'config': config},
            )
            hypertable_tasks.append(task)
        
        end = DummyOperator(task_id='end')
        
        # Set dependencies
        start >> validate
        validate >> hypertable_tasks
        hypertable_tasks >> end
        
    except Exception as e:
        print(f"Error loading configuration: {e}")
        # Create a dummy task if config fails to load
        error_task = DummyOperator(task_id='config_load_error')
        start >> error_task


