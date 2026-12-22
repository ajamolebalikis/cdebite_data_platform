variable "aws_region" {
  description = "AWS region for CDEBite development resources."
  type        = string
  default     = "eu-central-1"
}

variable "raw_bucket_name" {
  description = "Dedicated raw landing bucket; separate from the source Parquet bucket."
  type        = string
  default     = "cdebite-raw-054799275049-eu-central-1"
}
