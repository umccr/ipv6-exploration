Phase 2
================================================================================

Objective: does data actually flow over IPv6 between AWS and GCS without touching NAT?

- setup Google resource
- Spin up a minimal VPC with an IPv6 CIDR and an Egress-Only Internet Gateway (EIGW)
- Launch a small EC2 instance in a subnet with a `::/0` route via the EIGW and no IPv4 route to the internet
- Install `rclone` and configure both an S3 source and a GCS destination
- Copy a small test file and verify at the network level that the transfer used IPv6 — check with `ss -tnp`, or simply confirm the instance has no IPv4 internet path during transfer


Setup GCP side
--------------------------------------------------------------------------------

Set up the required Google infrastructure using the Google Cloud CLI. See details in [./gcp/README.md](./gcp/README.md).


Setup AWS side
--------------------------------------------------------------------------------

Set up the required AWS infrastructure using Terraform. See details in [./aws](./aws/README.md).


Checks
--------------------------------------------------------------------------------

Basic checks to test source/target reachability via IPv6 run from the worker instance.

```bash
# try to reach a IPv4 address (should fail/timeout)
curl --max-time 5 http://checkip.amazonaws.com

# try to reach a IPv6 address (should succeed)
curl -6 https://ipv6.icanhazip.com

# Confirm S3 resolves to IPv6
dig AAAA s3.dualstack.ap-southeast-2.amazonaws.com

# Confirm AWS CLI does not fall back to IPv4
# (we expect this to time out)
aws s3 ls

# Confirm at AWS CLI works using the dualstack IPv6 endpoint
aws configure set default.s3.use_dualstack_endpoint true
# (this should return a listing)
aws s3 ls

# List AWS Bucket using rclone
rclone lsd s3source:
rclone lsd s3source:ipv6-exploration-042906701326-ap-southeast-2
rclone ls s3source:ipv6-exploration-042906701326-ap-southeast-2/test/



# Confirm GCP resolves to IPv6
dig AAAA storage.googleapis.com

# List GCP Bucket using rclone
rclone lsd gcsdest:umccr-ipv6-exploration-bucket
rclone ls gcsdest:umccr-ipv6-exploration-bucket/test/
```


Test file upload, via AWS CLI, from EC2 to S3 (as throughput/speed reference)
NOTE: transfer time: 1m17.589s

```bash
[ec2-user@ip-10-0-1-69 temp]$ time aws s3 cp 10gb_file.bin  s3://ipv6-exploration-042906701326-ap-southeast-2/test/
upload: ./10gb_file.bin to s3://ipv6-exploration-042906701326-ap-southeast-2/test/10gb_file.bin

real    1m17.589s
user    0m19.774s
sys     0m19.506s
[ec2-user@ip-10-0-1-69 temp]$
```

Copy via `rclone` from AWS S3 to GCP storage bucket (as POC and for speed reference)
NOTE: transfer time: 2m47.0s

```bash
[ec2-user@ip-10-0-1-69 temp]$ rclone copy s3source:ipv6-exploration-042906701326-ap-southeast-2/test/10gb_file.bin   gcsdest:umccr-ipv6-exploration-bucket/test/   --progress   --log-level DEBUG
2026/03/17 04:44:26 DEBUG : Setting --gcs-bucket-policy-only "true" from environment variable RCLONE_GCS_BUCKET_POLICY_ONLY="true"
2026/03/17 04:44:26 DEBUG : rclone: Version "v1.73.2" starting with parameters ["rclone" "copy" "s3source:ipv6-exploration-042906701326-ap-southeast-2/test/10gb_file.bin" "gcsdest:umccr-ipv6-exploration-bucket/test/" "--progress" "--log-level" "DEBUG"]
2026/03/17 04:44:26 DEBUG : Creating backend with remote "s3source:ipv6-exploration-042906701326-ap-southeast-2/test/10gb_file.bin"
2026/03/17 04:44:26 DEBUG : Using config file from "/home/ec2-user/.config/rclone/rclone.conf"
2026/03/17 04:44:27 DEBUG : fs cache: renaming child cache item "s3source:ipv6-exploration-042906701326-ap-southeast-2/test/10gb_file.bin" to be canonical for parent "s3source:ipv6-exploration-042906701326-ap-southeast-2/test"
2026/03/17 04:44:27 DEBUG : Creating backend with remote "gcsdest:umccr-ipv6-exploration-bucket/test/"
2026/03/17 04:44:27 DEBUG : gcsdest: detected overridden config - adding "{_wgjs}" suffix to name
2026/03/17 04:44:27 DEBUG : fs cache: renaming cache item "gcsdest:umccr-ipv6-exploration-bucket/test/" to be canonical "gcsdest{_wgjs}:umccr-ipv6-exploration-bucket/test"
2026/03/17 04:44:27 DEBUG : 10gb_file.bin: Need to transfer - File not found at Destination
2026/03/17 04:47:14 DEBUG : 10gb_file.bin: size = 10485760000 OK
2026/03/17 04:47:14 DEBUG : 10gb_file.bin: Src hash empty - aborting Dst hash check
2026/03/17 04:47:14 INFO  : 10gb_file.bin: Copied (new)
Transferred:        9.766 GiB / 9.766 GiB, 100%, 64.245 MiB/s, ETA 0s
Transferred:            1 / 1, 100%
Elapsed time:      2m47.0s
2026/03/17 04:47:14 INFO  :
Transferred:        9.766 GiB / 9.766 GiB, 100%, 64.245 MiB/s, ETA 0s
Transferred:            1 / 1, 100%
Elapsed time:      2m47.0s
2026/03/17 04:47:14 DEBUG : 7 go routines active
[ec2-user@ip-10-0-1-69 temp]$
```

Socket monitoring snapshot via ss showing IPv6 address usage when transferring AWS -> GCP via rclone

```bash
tcp   ESTAB     4752902 0   [2406:da1c:1244:2a01:b58a:ca23:b8bc:12b9]:48936   [2406:da60:c000:c0::305:a94b]:https  users:(("rclone",pid=57973,fd=4))
tcp   ESTAB     0       0   [2406:da1c:1244:2a01:b58a:ca23:b8bc:12b9]:56134   [2404:6800:4006:800::201b]:https  users:(("rclone",pid=57973,fd=8))
```


Results
--------------------------------------------------------------------------------

We seem to be able to confirm that:
- IPv4 is blocked
- IPv6 is not blocked
- the AWS endpoints resolves to IPv6
- the GCP endpoint resolves to IPv6
- rclone can access AWS endpoint
- rclone can access GCP endpoint
- AWS CLI needs to be configured for IPv6 compatible dualstack endpoint to work (confirming IPv4 block)
- transfer seems to happen over IPv6 (based on ss socket monitoring)

NOTE: 
Some AWS endpoints have to be configured for metadata retrieval and operations
- VPC endpoints for SSM
The AWS CLI needs to be configured to use the dualstack endpoint in order to work
- used for test data upload to S3 from worker instance