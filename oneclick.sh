#!/usr/bin/env bash

set -e
set -o pipefail

log() { echo "$1"; }

check_prereqs() {
  for cmd in docker terraform aws; do
    if ! command -v $cmd &> /dev/null; then
      echo "$cmd not found. Please install it first."
      exit 1
    fi
  done
  
  if ! aws sts get-caller-identity &> /dev/null; then
    echo "AWS CLI not configured. Please run 'aws configure' first."
    exit 1
  fi
}

empty_ecr() {
  local region=$1
  if aws ecr describe-repositories --region "$region" --repository-names interview-challenge >/dev/null 2>&1; then
    local images=$(aws ecr list-images --region "$region" --repository-name interview-challenge --query 'imageIds[*].imageDigest' --output text 2>/dev/null)
    if [[ -n "$images" ]]; then
      local image_args=""
      for digest in $images; do
        image_args="$image_args imageDigest=$digest"
      done
      aws ecr batch-delete-image --region "$region" --repository-name interview-challenge --image-ids $image_args >/dev/null 2>&1 || true
    fi
  fi
}

clean_k8s_state() {
  terraform state rm kubernetes_deployment.interview_challenge 2>/dev/null || true
  terraform state rm kubernetes_service.interview_challenge 2>/dev/null || true
  terraform state rm kubernetes_ingress_v1.interview_challenge 2>/dev/null || true
  terraform state rm helm_release.aws_load_balancer_controller 2>/dev/null || true
}

destroy_mode() {
  log "Destroying all resources..."
  cd terraform
  terraform init -input=false >/dev/null
  
  log "Emptying ECR before destroying resources..."
  empty_ecr "$aws_region"
  
  log "Deleting Kubernetes workloads..."
  terraform destroy -auto-approve \
    -target=kubernetes_ingress_v1.interview_challenge \
    -target=kubernetes_service.interview_challenge \
    -target=kubernetes_deployment.interview_challenge \
    -target=helm_release.aws_load_balancer_controller || true
  
  log "Destroying infrastructure..."
  terraform destroy -auto-approve || { clean_k8s_state; terraform destroy -auto-approve; }
  
  log "All resources destroyed."
  exit 0
}

wait_for_alb() {
  if ! command -v kubectl &> /dev/null; then
    terraform output -raw django_app_url 2>/dev/null || echo "pending"
    return
  fi
  
  eval "$(terraform output -raw configure_kubectl 2>/dev/null)" >/dev/null 2>&1 || true
  
  for i in {1..60}; do
    local host=$(kubectl get ingress interview-challenge-ingress -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)
    [[ -n "$host" ]] && echo "http://$host" && return
    sleep 5
  done
  echo "pending"
}

# Main execution
log "Checking prerequisites..."
check_prereqs

aws_region=$(aws configure get region 2>/dev/null)

[[ "$1" =~ ^(--delete|-d|delete|--destroy|destroy)$ ]] && destroy_mode

cd terraform

log "Stage 1: Provisioning infrastructure..."
terraform init >/dev/null
terraform apply -auto-approve \
  -target=module.vpc \
  -target=module.eks \
  -target=aws_ecr_repository.interview_challenge \
  -target=aws_ecr_lifecycle_policy.interview_challenge \
  -target=aws_subnet.eks-controlplane-1 \
  -target=aws_subnet.eks-controlplane-2 \
  -target=aws_subnet.eks-controlplane-3 \
  -target=aws_iam_policy.aws_load_balancer_controller \
  -target=aws_iam_role.aws_load_balancer_controller \
  -target=aws_iam_role_policy_attachment.aws_load_balancer_controller \
  -target=helm_release.aws_load_balancer_controller

ecr_url=$(terraform output -raw ecr_repository_url 2>/dev/null)

log "Building and pushing Docker image..."
aws ecr get-login-password --region $aws_region 2>/dev/null | docker login --username AWS --password-stdin $ecr_url >/dev/null

cd ../django-site
IMAGE_TAG=$(date +%Y%m%d%H%M%S)
docker build --platform linux/amd64 -q -t interview-challenge:latest . >/dev/null
docker tag interview-challenge:latest $ecr_url:$IMAGE_TAG >/dev/null
docker tag interview-challenge:latest $ecr_url:latest >/dev/null
docker push $ecr_url:$IMAGE_TAG >/dev/null
docker push $ecr_url:latest >/dev/null

cd ../terraform
log "Deploying application to Kubernetes..."

if ! terraform apply -auto-approve -var="django_image=$ecr_url:$IMAGE_TAG" 2>&1 | tee /tmp/tf_apply.log; then
  if grep -q "Unexpected Identity Change" /tmp/tf_apply.log; then
    log "Fixing Terraform state issue..."
    clean_k8s_state
    terraform apply -auto-approve -var="django_image=$ecr_url:$IMAGE_TAG"
  else
    log "Terraform apply failed. Check logs above."
    exit 1
  fi
fi

log "Waiting for ALB (up to 5 minutes)..."
app_url=$(wait_for_alb)

if [[ "$app_url" == "pending" ]]; then
  log "ALB not ready yet. Check: kubectl get ingress interview-challenge-ingress"
  exit 0
fi

echo "Application URL: $app_url"
