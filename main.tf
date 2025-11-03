module "s3" {
  source                 = "./modules/s3"
  project_name           = var.project_name
  source_bucket_name     = var.source_bucket_name
  source_prefix          = var.source_prefix
  enable_versioning      = false
  lambda_verbose_logging = false
}
