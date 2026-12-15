output "raw_bucket_name" {
  description = "Dedicated CDEBite raw landing bucket."
  value       = aws_s3_bucket.raw_landing.bucket
}
