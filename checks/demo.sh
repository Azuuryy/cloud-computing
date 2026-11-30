#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./env.sh >/dev/null
: "${GROUP:?Set GROUP first}"

case "${1:-}" in
  deployer)
    credentials=$(aws sts assume-role --role-arn "arn:aws:iam::000000000000:role/$GROUP-deployer" \
      --role-session-name puff-demo --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
    read -r key secret token <<< "$credentials"
    as_deployer() {
      AWS_ACCESS_KEY_ID=$key AWS_SECRET_ACCESS_KEY=$secret AWS_SESSION_TOKEN=$token aws "$@"
    }
    as_deployer ecs describe-services --cluster "$GROUP" --services "$GROUP-app2" \
      --query 'services[0].serviceName' --output text
    if output=$(as_deployer s3api create-bucket --bucket "$GROUP-deployer-write-test" 2>&1); then
      aws s3api delete-bucket --bucket "$GROUP-deployer-write-test"
      echo 'Deployer unexpectedly created a bucket.' >&2
      exit 1
    fi
    printf '%s\n' "$output"
    [[ $output == *AccessDenied* || $output == *"not authorized"* ]]
    ;;
  pager)
    queue=$(aws sqs get-queue-url --queue-name "$GROUP-pager" --query QueueUrl --output text)
    aws cloudwatch put-metric-data --namespace "$GROUP" --metric-name Errors --value 3
    for _ in {1..6}; do
      body=$(aws sqs receive-message --queue-url "$queue" --wait-time-seconds 20 \
        --query 'Messages[0].Body' --output text)
      if [[ $body == *ALARM* && $body == *"$GROUP-errors"* ]]; then
        printf '%s\n' "$body"
        exit 0
      fi
    done
    echo 'No alarm delivered to the pager within 120 seconds.' >&2
    exit 1
    ;;
  load)
    wait_for_count() {
      local count
      for _ in {1..24}; do
        count=$(aws ecs describe-services --cluster "$GROUP" --services "$GROUP-app2" \
          --query 'services[0].desiredCount' --output text)
        if [[ $count == "$1" ]]; then
          printf 'Desired count: %s\n' "$count"
          return
        fi
        sleep 5
      done
      echo "Expected $1 tasks, observed $count." >&2
      return 1
    }
    aws cloudwatch put-metric-data --namespace "$GROUP" --metric-name Load --value 95
    wait_for_count 3
    aws cloudwatch put-metric-data --namespace "$GROUP" --metric-name Load --value 10
    wait_for_count 2
    aws logs tail "/aws/lambda/$GROUP-scaler" --since 10m
    ;;
  kill)
    dns=$(aws elbv2 describe-load-balancers --names "$GROUP-alb2" \
      --query 'LoadBalancers[0].DNSName' --output text)
    task=$(aws ecs list-tasks --cluster "$GROUP" --service-name "$GROUP-app2" \
      --query 'taskArns[0]' --output text)
    [[ -n $task && $task != None ]]
    aws ecs stop-task --cluster "$GROUP" --task "$task" --reason 'Puff availability drill' >/dev/null &
    stop=$!
    for _ in {1..12}; do
      curl -sS --max-time 3 -o /dev/null -w '%{http_code}\n' "http://$dns/" || true
      sleep 1
    done
    wait "$stop"
    aws ecs wait services-stable --cluster "$GROUP" --services "$GROUP-app2"
    aws ecs list-tasks --cluster "$GROUP" --service-name "$GROUP-app2" \
      --query 'taskArns[]' --output text
    ;;
  *)
    echo 'Usage: bash checks/demo.sh deployer|pager|load|kill' >&2
    exit 2
    ;;
esac
