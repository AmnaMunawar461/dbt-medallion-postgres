import os
import random
import sys

import pendulum

AIRFLOW_HOME = os.getenv('AIRFLOW_HOME', '')
scripts_location = AIRFLOW_HOME + "/scripts/bap"
sys.path.insert(0, scripts_location)

from airflow import DAG
from airflow.operators.dummy import DummyOperator
from airflow.operators.python import PythonOperator
from airflow.utils.dates import days_ago
from datetime import datetime
from airflow.providers.slack.operators.slack_webhook import SlackWebhookOperator
from airflow.utils.trigger_rule import TriggerRule
from greensight.genericEksPodOperatorTasks import genericEksPodOperatorTasks
from airflow.models.param import Param
from airflow.models import Variable

utc_date = days_ago(1)
local_tz = pendulum.timezone("Asia/Karachi")

default_args = {
    "owner": "bazaar-admin",
    "depends_on_past": False,
    "start_date": datetime(
        utc_date.year, utc_date.month, utc_date.day, tzinfo=local_tz
    ),
    "retries": 0,
    "retry_delay": 60 + random.randrange(5, 30, 5),
    "retry_exponential_backoff": True,
    "max_retry_delay": 300,

}

dag_params = {
    "model_name": Param(
        default="customer_order_details",
        type="string",
        description="model_name"
    )
}


def log_dag_run_conf(**context):
    """Log the DAG run configuration for debugging"""
    dag_run = context['dag_run']
    conf = dag_run.conf or {}
    params = context.get('params', {})
    
    print("=" * 50)
    print("DAG RUN CONFIGURATION:")
    print(f"DAG Run ID: {dag_run.run_id}")
    print(f"Execution Date: {dag_run.execution_date}")
    
    # Extract specific parameters from conf or params
    model_name = conf.get('model') or params.get('model_name', 'customer_order_details')
    
    print(f"Model Name: {model_name}")
    print("=" * 50)
    
    return {
        'model_name': model_name,
        'conf': conf
    }

timescale_cnpg_db_host = Variable.get("timescale-cnpg-host")
timescale_cnpg_db_user = Variable.get("timescale-cnpg-user")
timescale_cnpg_db_password = Variable.get("timescale-cnpg-password")

with DAG(
    "sync_postgres_codebase",
    default_args=default_args,
    schedule_interval=None,
    concurrency=1,
    params=dag_params,
    max_active_runs=1,
    catchup=False
) as dag:
    start = DummyOperator(
        task_id='start',
        dag=dag
    )
    
    # Debug task to log received parameters
    log_parameters = PythonOperator(
        task_id='log_parameters',
        python_callable=log_dag_run_conf,
        provide_context=True,
        dag=dag
    )
    sync_postgres_codebase = genericEksPodOperatorTasks(
        task_id="sync_postgres_codebase",
        pod_name="sync_postgres_codebase_{{ params.model_name }}",
        cmd=["make", "run-command",
             f"dag_name={dag.dag_id}",
             "model={{ params.model_name }}",
             "project=projects/timescale",
           ],
        env_vars={
            "PROFILE": "timescale-cnpg",
            "timescale_cnpg_db_host": timescale_cnpg_db_host,
            "timescale_cnpg_db_user": timescale_cnpg_db_user,
            "timescale_cnpg_db_password": timescale_cnpg_db_password
        },
        task_fail_slack_alert=None,
        labels={"realtime": "customer_whatsapp_order"},
        trigger_rule=None,
        node_selector={"domain": "bots"},
    )
    end = DummyOperator(
        task_id='end',
        dag=dag
    )
    
    # Set task dependencies
    start >> log_parameters >> sync_postgres_codebase >> end
