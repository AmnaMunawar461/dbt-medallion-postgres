project=
build:
	docker build -t $(IMAGE_PATH):$(TAG) .

install-dbt:
	pip3 install dbt-core dbt-trino

run_all_models:
	dbt run --project-dir ./$(project) --profiles-dir ./ --full-refresh

run_all:
	make run_ghalib && make seed && make run_external && make run_silver && make run_gold

debug:
	dbt debug --project-dir ./$(project) 

run_script:
	python3 scripts/$(file_name) 

clean_environment:
	dbt clean --project-dir ./$(project) 

install_deps: clean_environment
	dbt deps --project-dir ./$(project) 

seed:
	dbt seed --project-dir ./$(project) --profiles-dir ./ --full-refresh
	
docs:
	dbt docs generate --project-dir ./$(project) --profiles-dir ./ && dbt docs serve --port 8081 --project-dir ./$(project) --profiles-dir ./

select-full-refresh:
	dbt run --project-dir ./$(project) --profiles-dir ./ --full-refresh --select $(model)

select-folder:
	dbt run --project-dir ./$(project)  --profiles-dir ./ --models $(model)

select:
	set -a ; . ./.env ; set +a	
	$(eval include .env)
	dbt run --project-dir ./$(project)  --profiles-dir ./ --select $(model)

select-tags:
	dbt deps
	dbt run --project-dir ./$(project)  --profiles-dir ./ --select tag:$(tag)

select-build:
	dbt build --project-dir ./$(project)  --profiles-dir ./ --select $(model)

build-all:
	dbt build --project-dir ./$(project)  --profiles-dir ./

test:
	dbt test --profiles-dir ./ --select *$(model)*


translate:
	. venv/bin/activate; python translate_dbt_model.py $(model_file) $(schema) $(partition_key) $(tag) $(storage_layer)

# install:
# 	rm -rf venv
# 	python3.11 -m pip install virtualenv
# 	virtualenv venv
# 	. venv/bin/activate && pip install -r requirements.txt

# freshness:
# 	dbt --cache-selected-only source freshness --target-path ${target_path}
# 	python3 scripts/freshness_report.py ${target_path}sources.json
# 	rm -rf  ${target_path}

# run-initial:
# 	dbt clean
# 	dbt deps
# 	dbt --cache-selected-only run --project-dir ./$(project)  --profiles-dir ./ --select tag:$(tag) --target-path /opt/airflow/dbt_repos/run_results/$(dag_name)

run-command:
	dbt clean
	dbt deps
	dbt --cache-selected-only run --project-dir ./$(project)  --profiles-dir ./ -m $(model) --target-path /opt/airflow/dbt_repos/run_results/$(dag_name)


# run-initial-vars:
# 	dbt clean
# 	dbt deps
# 	dbt --cache-selected-only run --project-dir ./$(project) --profiles-dir ./ --select tag:$(tag) $(if $(VARS),--vars "$(VARS)")


# run-dbt-operator:
# 	dbt --cache-selected-only run --project-dir ./$(project)  --profiles-dir ./ --select tag:$(tag) --target-path /opt/airflow/dbt_repos/run_results/$(dag_name)


# run-initial-test:
# 	dbt clean
# 	dbt deps
# 	dbt --cache-selected-only test --project-dir ./$(project) --profiles-dir ./ --select tag:$(tag) $(if $(VARS),--vars "$(VARS)") --target-path /opt/airflow/dbt_repos/run_results/$(dag_name)

# run-retry:
# 	dbt clean
# 	dbt deps
# 	dbt --cache-selected-only run --select result:error result:skipped --state /opt/airflow/dbt_repos/run_results/$(dag_name) --target-path /opt/airflow/dbt_repos/run_results/$(dag_name) --no-partial-parse

# run-retry-dbt-operator:
# 	dbt --cache-selected-only run --select result:error result:skipped --state /opt/airflow/dbt_repos/run_results/$(dag_name) --target-path /opt/airflow/dbt_repos/run_results/$(dag_name) --no-partial-parse


# CHECK_PID_CMD := sudo lsof -i:80 | grep tsh | awk '{print $2}'

# run_model_command_line:
# 	if [ -n "`$(CHECK_PID_CMD)`" ]; then \
# 		echo "****** Trino Jetpack Working Correctly ******"; \
# 		export PROFILE=trino-local; \
# 		dbt --cache-selected-only run -m $(model); \
# 	else \
#   		echo "****** Trino Jetpack Not Working Connecting now ******"; \
#   		$(MAKE) call_kill_process; \
#   		export PROFILE=trino-local; \
#         dbt --cache-selected-only run -m $(model); \
#   	fi

# call_kill_process:
# 	@bash -c 'read -p "Enter your email: " email; \
# 	echo "You entered: $$email"; \
# 	$(MAKE) proxy_connect email=$$email'

# dbt_deployment_commands:
# 	@bash deploy.sh


# run-tag-with-upstream:
# 	dbt clean
# 	dbt deps
# 	dbt --cache-selected-only run --project-dir ./$(project)  --profiles-dir ./ --select +tag:$(tag) --target-path /opt/airflow/dbt_repos/run_results/$(dag_name)