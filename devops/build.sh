#!/bin/bash
cd ..

linter(){
  pip install flake8
  if ! flake8 --count --select=E9,F63,F7,F82 --show-source --statistics dags/workflows/; then
    echo "Flake8 detected errors. Failing pipeline."
    exit 1
  fi
}

changes_in_model(){
  
  GIT_PREVIOUS_COMMIT=$(git rev-parse --short "HEAD^")
  CHANGE_IN_PRODUCT_CATALOG_FILE=$(git diff --name-only $GIT_PREVIOUS_COMMIT  models/product_catalog.sql)
  CHANGE_IN_CUSTOMER_ORDER_FILE=$(git diff --name-only $GIT_PREVIOUS_COMMIT  models/customer_order_details.sql)

  }


call_n8n_webhook(){
  local model_name=$1
  echo "Changes detected in $model_name model, triggering n8n webhook..."
  response=$(curl -s -w "HTTPSTATUS:%{http_code}" \
          -X POST "$N8N_WEBHOOK_URL" \
          -H "Content-Type: application/json" \
          -d "{
              \"model_name\": \"${model_name}\"
          }")

      body=$(echo "$response" | sed -E 's/HTTPSTATUS\:[0-9]{3}$//')
      status=$(echo "$response" | tr -d '\n' | sed -E 's/.*HTTPSTATUS:([0-9]{3})$/\1/')
      echo "url : $N8N_WEBHOOK_URL"
      if [[ "$status" =~ ^(200|201)$ ]]; then
          echo "Success! Model $model_name triggered via n8n"
          echo "Response: $body"
      else
          echo "Error! HTTP Status: $status"
          echo "Response: $body"
          echo "Failed to trigger model $model_name"
          return 1
      fi
  }

build_image() {
  N8N_WEBHOOK_URL="https://n8n.bazaar-engineering.com/webhook/model"
  
  dockerd &
  echo "Get ECR Creds "
  aws ecr get-login-password --region ap-southeast-1 | docker login --username AWS --password-stdin 256199385484.dkr.ecr.ap-southeast-1.amazonaws.com

	echo "Upload image to ECR"
	docker build --platform linux/amd64 -t 256199385484.dkr.ecr.ap-southeast-1.amazonaws.com/dbt:medallion-postgres -f docker/Dockerfile  --build-arg DBT_ENV_SECRET_GIT_CREDENTIAL=${GITHUB_TOKEN} . && docker push 256199385484.dkr.ecr.ap-southeast-1.amazonaws.com/dbt:medallion-postgres

  changes_in_model

  echo "url : $N8N_WEBHOOK_URL"
  if [ -n "$CHANGE_IN_PRODUCT_CATALOG_FILE" ]; then
      call_n8n_webhook "product_catalog"
  else
      echo "No changes detected in product catalog model, skipping n8n webhook trigger"
  fi

  if [ -n "$CHANGE_IN_CUSTOMER_ORDER_FILE" ]; then
      call_n8n_webhook "customer_order_details"
    else
        echo "No changes detected in customer order details model, skipping n8n webhook trigger"
    fi

}

linter
build_image




