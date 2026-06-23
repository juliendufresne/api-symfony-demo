# JWT Key Management

Covers key pair generation, SSM population, and rotation.

---

## Key pair generation

Generate an RSA key pair outside Docker using OpenSSL:

```bash
# Create a local working directory (not inside the repo — keys must not be committed)
mkdir -p /tmp/jwt-keys && cd /tmp/jwt-keys

# Generate private key with passphrase
openssl genrsa -aes256 -passout pass:"$JWT_PASSPHRASE" -out private.pem 4096

# Extract public key
openssl rsa -in private.pem -passin pass:"$JWT_PASSPHRASE" -pubout -out public.pem
```

Choose a strong random passphrase:

```bash
JWT_PASSPHRASE="$(openssl rand -hex 32)"
echo "Passphrase: $JWT_PASSPHRASE"
```

---

## Push PEM content to SSM

Push the passphrase and both keys as SSM SecureString parameters. Replace
`<env>` with `production`, `staging`, or the preview PR name (e.g.
`preview-42`).

```bash
PROJ="<project-name>"
ENV="<env>"

aws ssm put-parameter \
  --name "/${PROJ}/${ENV}/jwt-passphrase" \
  --type SecureString \
  --value "$JWT_PASSPHRASE" \
  --overwrite

aws ssm put-parameter \
  --name "/${PROJ}/${ENV}/jwt-secret-key" \
  --type SecureString \
  --value "$(cat private.pem)" \
  --overwrite

aws ssm put-parameter \
  --name "/${PROJ}/${ENV}/jwt-public-key" \
  --type SecureString \
  --value "$(cat public.pem)" \
  --overwrite
```

After pushing, delete the local key files:

```bash
rm -f /tmp/jwt-keys/private.pem /tmp/jwt-keys/public.pem
```

---

## Preview environments

All preview PRs can share a single key pair. After `terraform apply` creates the
`preview-<pr_number>/jwt-*` SSM parameters with `PLACEHOLDER` values, populate
them with the same key pair used for all preview environments:

```bash
# Push the shared preview key pair to the new PR's parameters
PROJ="<project-name>"
PR="<pr_number>"

aws ssm put-parameter --name "/${PROJ}/preview-${PR}/jwt-passphrase" \
  --type SecureString --value "$(aws ssm get-parameter --name /${PROJ}/preview-1/jwt-passphrase --with-decryption --query Parameter.Value --output text)" --overwrite
aws ssm put-parameter --name "/${PROJ}/preview-${PR}/jwt-secret-key" \
  --type SecureString --value "$(aws ssm get-parameter --name /${PROJ}/preview-1/jwt-secret-key --with-decryption --query Parameter.Value --output text)" --overwrite
aws ssm put-parameter --name "/${PROJ}/preview-${PR}/jwt-public-key" \
  --type SecureString --value "$(aws ssm get-parameter --name /${PROJ}/preview-1/jwt-public-key --with-decryption --query Parameter.Value --output text)" --overwrite
```

Replace `preview-1` with the reference PR that holds the canonical preview key
pair.

---

## Key rotation

Tokens have a 3600 s (1 hour) TTL. After rotating keys, clients with tokens
signed by the old key will receive 401 after at most 1 hour.

1. Generate a new key pair (see above).
2. Push the new PEM content to SSM (overwriting the old values).
3. Redeploy the ECS service — the new task picks up the new SSM values at
   startup.
4. Old tokens expire within the TTL; no forced re-authentication is needed
   unless immediate revocation is required.

For immediate revocation: deploy first, then force-replace running tasks so all
instances load the new keys simultaneously.

---

## Local development

Keys for local development are stored in `config/jwt/` (gitignored):

```bash
make jwt-keys        # generates config/jwt/private.pem and config/jwt/public.pem
make install         # runs jwt-keys as part of the full setup flow
```

The passphrase for local dev is committed in `.env` (`JWT_PASSPHRASE`). It is
harmless without the private key and is never used in production.
