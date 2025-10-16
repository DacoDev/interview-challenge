# Main Terraform configuration for Interview Challenge
# This file orchestrates the infrastructure components

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.4.0"

  name = "${var.project_name}-vpc"
  cidr = var.vpc_cidr

  region          = var.aws_region
  azs             = data.aws_availability_zones.available.names
  private_subnets = var.private_subnet_cidrs
  public_subnets  = var.public_subnet_cidrs

  enable_nat_gateway   = true
  single_nat_gateway   = true
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(
    local.common_tags,
    {
      "kubernetes.io/cluster/${var.project_name}-eks" = "shared"
    }
  )

  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }
}

resource "aws_subnet" "eks-controlplane-1" {
  vpc_id            = module.vpc.vpc_id
  cidr_block        = var.eks_controlplane_cidrs[0]
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    "Name"                                          = "${var.project_name}-eks-controlplane-1"
    "kubernetes.io/cluster/${var.project_name}-eks" = "shared"
  }
}

resource "aws_subnet" "eks-controlplane-2" {
  vpc_id            = module.vpc.vpc_id
  cidr_block        = var.eks_controlplane_cidrs[1]
  availability_zone = data.aws_availability_zones.available.names[1]

  tags = {
    "Name"                                          = "${var.project_name}-eks-controlplane-2"
    "kubernetes.io/cluster/${var.project_name}-eks" = "shared"
  }
}

resource "aws_subnet" "eks-controlplane-3" {
  vpc_id            = module.vpc.vpc_id
  cidr_block        = var.eks_controlplane_cidrs[2]
  availability_zone = data.aws_availability_zones.available.names[2]

  tags = {
    "Name"                                          = "${var.project_name}-eks-controlplane-3"
    "kubernetes.io/cluster/${var.project_name}-eks" = "shared"
  }
}


module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.3.2"

  name               = "${var.project_name}-eks"
  kubernetes_version = var.eks_cluster_version

  control_plane_subnet_ids = [aws_subnet.eks-controlplane-1.id, aws_subnet.eks-controlplane-2.id, aws_subnet.eks-controlplane-3.id]

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  authentication_mode = "API"

  endpoint_public_access = true

  endpoint_public_access_cidrs = ["73.153.130.149/32"]

  enable_cluster_creator_admin_permissions = true

  addons = {
    vpc-cni = {
      addon_version  = "v1.20.3-eksbuild.1"
      before_compute = true
      configuration_values = jsonencode({
        env = {
          ENABLE_PREFIX_DELEGATION = "true"
        }
      })
    }
    kube-proxy = {
      addon_version = "v1.33.3-eksbuild.10"
    }
    coredns = {
      addon_version = "v1.12.4-eksbuild.1"
    }
    external-dns = {
      addon_version = "v0.19.0-eksbuild.2"
    }
    kube-state-metrics = {
      addon_version = "v2.17.0-eksbuild.2"
    }
    metrics-server = {
      addon_version = "v0.8.0-eksbuild.2"
    },
    eks-node-monitoring-agent = {
      addon_version = "v1.4.0-eksbuild.2"
    }
    cert-manager = {
      addon_version = "v1.18.2-eksbuild.2"
    }
    eks-pod-identity-agent = {
      addon_version = "v1.3.8-eksbuild.2"
    }
  }

  eks_managed_node_groups = {
    default = {
      name         = "${var.project_name}"
      min_size     = var.node_group_min_size
      max_size     = var.node_group_max_size
      desired_size = var.node_group_desired_size

      instance_types = var.node_instance_types
      capacity_type  = "ON_DEMAND"

      use_name_prefix = false

      iam_role_additional_policies = {
        AmazonEKSWorkerNodePolicy          = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
        AmazonEKS_CNI_Policy               = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
        AmazonEC2ContainerRegistryReadOnly = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
        AmazonSSMManagedInstanceCore       = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
        AmazonEKSClusterPolicy             = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
        AmazonEKSNetworkingPolicy          = "arn:aws:iam::aws:policy/AmazonEKSNetworkingPolicy"
        AmazonEKSLoadBalancingPolicy       = "arn:aws:iam::aws:policy/AmazonEKSLoadBalancingPolicy"
        AmazonEKSComputePolicy             = "arn:aws:iam::aws:policy/AmazonEKSComputePolicy"
        AmazonEKSBlockStoragePolicy        = "arn:aws:iam::aws:policy/AmazonEKSBlockStoragePolicy"
      }
    }
  }
  tags = local.common_tags
}
