output "bucket_name" {
  description = "Set as persistentStorage.s3.bucket in the SpinnakerService"
  value       = aws_s3_bucket.spinnaker.bucket
}

output "role_arn" {
  value = aws_iam_role.spinnaker.arn
}
