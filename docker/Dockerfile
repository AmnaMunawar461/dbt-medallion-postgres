FROM 256199385484.dkr.ecr.ap-southeast-1.amazonaws.com/dbt:base-image

ARG DBT_ENV_SECRET_GIT_CREDENTIAL
ENV DBT_ENV_SECRET_GIT_CREDENTIAL $DBT_ENV_SECRET_GIT_CREDENTIAL

COPY requirements.txt .
RUN pip install -r requirements.txt
RUN rm -f requirements.txt

WORKDIR /app
COPY . /app
RUN dbt deps
