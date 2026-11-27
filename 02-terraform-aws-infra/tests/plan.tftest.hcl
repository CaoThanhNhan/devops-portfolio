# Runs the whole configuration against a mocked AWS provider: no account, no credentials, no cost.
# It proves the wiring between resources and the input guards. It does not prove AWS accepts it.

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["ap-southeast-1a", "ap-southeast-1b", "ap-southeast-1c"]
    }
  }

  mock_data "aws_ami" {
    defaults = {
      id = "ami-0123456789abcdef0"
    }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address = "deploylog-dev.example.internal"
      master_user_secret = [{
        kms_key_id    = "mock"
        secret_arn    = "arn:aws:secretsmanager:ap-southeast-1:000000000000:secret:mock"
        secret_status = "active"
      }]
    }
  }
}

variables {
  admin_cidr     = "203.0.113.7/32"
  ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPlaceholderKeyUsedOnlyByTheTests tests"
}

run "database_is_private_and_encrypted" {
  command = apply

  assert {
    condition     = aws_db_instance.this.publicly_accessible == false
    error_message = "The database must not be publicly accessible."
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted
    error_message = "Database storage must be encrypted."
  }

  assert {
    condition     = aws_db_instance.this.manage_master_user_password
    error_message = "The password must be generated and kept by AWS, not passed through Terraform."
  }

  assert {
    condition     = length(setsubtract(aws_db_subnet_group.this.subnet_ids, module.network.private_subnet_ids)) == 0
    error_message = "The database subnet group must contain private subnets only."
  }
}

run "database_accepts_only_the_app_security_group" {
  command = apply

  assert {
    condition     = length(aws_security_group.db.ingress) == 1
    error_message = "The database security group must have exactly one ingress rule."
  }

  assert {
    condition = alltrue([
      for r in aws_security_group.db.ingress :
      r.from_port == 5432 && contains(r.security_groups, aws_security_group.app.id) && (r.cidr_blocks == null ? true : length(r.cidr_blocks) == 0)
    ])
    error_message = "PostgreSQL must be reachable from the app security group only, never from a CIDR range."
  }
}

run "ssh_is_limited_to_the_admin_address" {
  command = apply

  assert {
    condition = alltrue([
      for r in aws_security_group.app.ingress :
      r.from_port != 22 || (contains(r.cidr_blocks, "203.0.113.7/32") && !contains(r.cidr_blocks, "0.0.0.0/0"))
    ])
    error_message = "SSH must be open to admin_cidr only."
  }

  assert {
    condition     = aws_instance.app.metadata_options[0].http_tokens == "required"
    error_message = "The instance must require IMDSv2."
  }

  assert {
    condition     = aws_instance.app.root_block_device[0].encrypted
    error_message = "The root volume must be encrypted."
  }
}

run "ssh_open_to_the_world_is_rejected" {
  command = plan

  variables {
    admin_cidr = "0.0.0.0/0"
  }

  expect_failures = [var.admin_cidr]
}

run "unknown_environment_is_rejected" {
  command = plan

  variables {
    environment = "prod"
  }

  expect_failures = [var.environment]
}

run "production_turns_on_the_guards" {
  command = plan

  variables {
    environment = "production"
  }

  assert {
    condition     = aws_db_instance.this.deletion_protection
    error_message = "Production must have deletion protection."
  }

  assert {
    condition     = aws_db_instance.this.skip_final_snapshot == false
    error_message = "Production must take a final snapshot."
  }
}
