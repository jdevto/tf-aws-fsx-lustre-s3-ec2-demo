output "s3_bucket_name" {
  value = aws_s3_bucket.destination.id
}

output "s3_bucket_arn" {
  value = aws_s3_bucket.destination.arn
}
