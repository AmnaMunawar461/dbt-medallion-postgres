FROM 256199385484.dkr.ecr.ap-southeast-1.amazonaws.com/dbt:base-image


ARG DBT_ENV_SECRET_GIT_CREDENTIAL
# Don't persist credentials in ENV - only use during build if needed

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && rm -f requirements.txt

WORKDIR /app
COPY . /app

RUN dbt deps

# Run as non-root user
USER 1000