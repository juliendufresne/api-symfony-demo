# APP_SECRET Rotation

## Background

`APP_SECRET` is used by Symfony to sign cookies, CSRF tokens, and any value
produced by `UriSigner` or `TokenGenerator`. Rotating it **immediately
invalidates** all outstanding signed URLs and active sessions. Plan the rotation
during a low-traffic window and coordinate with the team.

`APP_SECRET` is stored as an SSM SecureString parameter — one per environment.
The parameter ARN is wired into the ECS task definition via `valueFrom` and
injected into the container at task launch. Changing the SSM value alone does
nothing until ECS tasks are recycled.

## Resolution

**1. Generate a new secret.**

```bash
openssl rand -hex 32
# example output: a3f8c2d...
```

Do this separately for each environment you are rotating.

**2. Update the SSM parameter.**

```bash
aws ssm put-parameter \
  --name "/<project>/<environment>/APP_SECRET" \
  --value "<new-secret>" \
  --type SecureString \
  --overwrite \
  --region "<aws_region>"
```

Repeat for staging and/or production as needed.

**3. Force a new ECS deployment to recycle tasks.**

The tasks currently running still hold the old secret in memory. Force a
redeployment so every task picks up the new SSM value at launch:

```bash
aws ecs update-service \
  --cluster "<cluster_name>" \
  --service "<service_name>" \
  --force-new-deployment \
  --region "<aws_region>"
```

Watch the deployment converge:

```bash
aws ecs wait services-stable \
  --cluster "<cluster_name>" \
  --services "<service_name>" \
  --region "<aws_region>"
```

**4. Verify.**

```bash
curl -sf https://api.<your-domain>/health && echo "OK"
```

**5. Communicate the impact.**

Notify users that active sessions have been invalidated and a re-login is
required. Any signed URLs issued before the rotation (download links, email
verification links, password-reset links) are now invalid — re-issue them if
necessary.

## Rollback

If the new secret causes problems, repeat steps 2–4 with the previous secret
value. Keep the old secret in a secure note until the rotation is confirmed
stable.
