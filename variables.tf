variable "project_name" {
  description = "Name of the project"
  type        = string
  default     = "fsx-lustre-s3-ec2"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-southeast-2"
}

variable "availability_zones" {
  description = "List of availability zones"
  type        = list(string)
  default     = ["ap-southeast-2a", "ap-southeast-2b"]
}

variable "one_nat_gateway_per_az" {
  description = "Should be true if you want one NAT Gateway per availability zone. Otherwise, one NAT Gateway will be used for all AZs."
  type        = bool
  default     = false
}

variable "source_bucket_name" {
  description = "Name/ARN of the public source bucket (e.g., GeoNet bucket)"
  type        = string
}

variable "source_prefix" {
  description = "Prefix path in source bucket to filter objects for copying (e.g., `data/2024/` - only objects starting with this prefix will be in manifest)"
  type        = string
}
