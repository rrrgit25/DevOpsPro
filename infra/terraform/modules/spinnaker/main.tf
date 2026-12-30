data "aws_caller_identity" "current" {}

locals {
  bucket_name = "${var.name}-${data.aws_caller_identity.current.account_id}"
}

# ---------------------------------------------------------------- Front50 / Kayenta storage
resource "aws_kms_key" "spinnaker" {
  description             = "Encrypts Spinnaker pipeline and canary storage"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = var.tags
}

resource "aws_s3_bucket" "spinnaker" {
  bucket = local.bucket_name
  tags   = var.tags
}

resource "aws_s3_bucket_versioning" "spinnaker" {
  bucket = aws_s3_bucket.spinnaker.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "spinnaker" {
  bucket = aws_s3_bucket.spinnaker.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.spinnaker.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "spinnaker" {
  bucket                  = aws_s3_bucket.spinnaker.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------------------------------------------------------------- IAM via EKS Pod Identity
data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "spinnaker" {
  name               = var.name
  assume_role_policy = data.aws_iam_policy_document.trust.json
  tags               = var.tags
}

data "aws_iam_policy_document" "spinnaker" {
  statement {
    sid       = "Storage"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.spinnaker.arn, "${aws_s3_bucket.spinnaker.arn}/*"]
  }
  statement {
    sid       = "StorageKey"
    actions   = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.spinnaker.arn]
  }
  statement {
    sid       = "DescribeTargetClusters"
    actions   = ["eks:DescribeCluster"]
    resources = [for t in data.aws_eks_cluster.target : t.arn]
  }
}

resource "aws_iam_role_policy" "spinnaker" {
  name   = "spinnaker"
  role   = aws_iam_role.spinnaker.id
  policy = data.aws_iam_policy_document.spinnaker.json
}

resource "aws_eks_pod_identity_association" "spinnaker" {
  cluster_name    = var.host_cluster_name
  namespace       = var.namespace
  service_account = var.service_account
  role_arn        = aws_iam_role.spinnaker.arn
  tags            = var.tags
}

# ---------------------------------------------------------------- Deploy access (least privilege)
data "aws_eks_cluster" "target" {
  for_each = var.deploy_targets
  name     = each.value.cluster_name
}

resource "aws_eks_access_entry" "spinnaker" {
  for_each      = var.deploy_targets
  cluster_name  = each.value.cluster_name
  principal_arn = aws_iam_role.spinnaker.arn
  type          = "STANDARD"
  tags          = var.tags
}

# Edit rights only inside the app namespaces of each target, never cluster-admin.
resource "aws_eks_access_policy_association" "spinnaker" {
  for_each      = var.deploy_targets
  cluster_name  = each.value.cluster_name
  principal_arn = aws_iam_role.spinnaker.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"

  access_scope {
    type       = "namespace"
    namespaces = each.value.namespaces
  }

  depends_on = [aws_eks_access_entry.spinnaker]
}
