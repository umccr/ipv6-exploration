AWS setup for IPv6 exploration
================================================================================

We use Terraform to create the necessary resources for the exploration.

We split the resources into two stacks:
- 0-base: a stack for the base infrastructure
- 1-worker: a stack to create an EC2 instance for exploration

Keeping these separate allows us to create and destroy the (possibly expensive) worker instance without having tear down and re-create all base resources.


Requirements
--------------------------------------------------------------------------------

- AWS CLI installed (with SSM support/plugin)
- AWS account for testing and sufficient AWS permissions
- Terraform installed


Usage
--------------------------------------------------------------------------------

Basic usage:
```bash
# Initialization
terraform init
# Creation
terraform apply
# Destruction
terraform destroy
```

Create the base infrastructure:
```bash
cd phase1/aws/0-base
terraform apply
```

Create the worker instance:
```bash
cd phase1/aws/1-worker
# Create the worker
terraform apply
# Remove the worker
terraform destroy
```


EC2 worker configuration
--------------------------------------------------------------------------------


Connect to the instance
```bash
cd ./1-worker/
aws ssm start-session --target $(terraform output -raw instance_id)
```


Basic setup:
```bash
# install some basic tooling
sudo yum install -y tmux vim dnsutils tcpdump

# switch to ec2-user
sudo su ec2-user

# start a tmux session that persists across instance reconnects
tmux

# install rclone
curl https://rclone.org/install.sh | sudo bash

```


```bash
# Need env var to avoid GCP bucket access error
# See: https://serverfault.com/questions/1108148/google-cloud-s3-rclone-error-400-cannot-insert-legacy-acl-for-an-object-when
export RCLONE_GCS_BUCKET_POLICY_ONLY=true
# Run the rclone command
rclone copy s3source:ipv6-exploration-042906701326-ap-southeast-2/test/test.txt \
  gcsdest:umccr-ipv6-exploration-bucket/test/ \
  --progress \
  --log-level INFO
```

