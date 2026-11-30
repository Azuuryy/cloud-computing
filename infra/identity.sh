#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./env.sh >/dev/null
: "${GROUP:?Set GROUP first}"

aws iam get-group --group-name "$GROUP-admins" >/dev/null 2>&1 ||
  aws iam create-group --group-name "$GROUP-admins" >/dev/null
aws iam attach-group-policy --group-name "$GROUP-admins" --policy-arn arn:aws:iam::aws:policy/AdministratorAccess

for user in "$GROUP-nathan" "$GROUP-auditor"; do
  aws iam get-user --user-name "$user" >/dev/null 2>&1 ||
    aws iam create-user --user-name "$user" >/dev/null
done
aws iam add-user-to-group --group-name "$GROUP-admins" --user-name "$GROUP-nathan"
aws iam put-user-policy --user-name "$GROUP-auditor" --policy-name read-only \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:ListAllMyBuckets","ec2:Describe*"],"Resource":"*"}]}'

keys=$(aws iam create-access-key --user-name "$GROUP-auditor" \
  --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)
read -r key secret <<< "$keys"
trap 'aws iam delete-access-key --user-name "$GROUP-auditor" --access-key-id "$key" >/dev/null' EXIT

AWS_ACCESS_KEY_ID=$key AWS_SECRET_ACCESS_KEY=$secret aws s3api list-buckets >/dev/null
if output=$(AWS_ACCESS_KEY_ID=$key AWS_SECRET_ACCESS_KEY=$secret \
  aws s3api create-bucket --bucket "$GROUP-auditor-write-test" 2>&1); then
  aws s3api delete-bucket --bucket "$GROUP-auditor-write-test"
  echo "Auditor unexpectedly created a bucket." >&2
  exit 1
fi
printf '%s\n' "$output"
[[ $output == *AccessDenied* || $output == *UnauthorizedOperation* ]]
