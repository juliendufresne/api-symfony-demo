import secrets
import string
import urllib.parse

import boto3
import pg8000.native


def lambda_handler(event, context):
    arn = event["SecretId"]
    step = event["Step"]
    token = event.get("ClientRequestToken")
    sm = boto3.client("secretsmanager")

    if step == "createSecret":
        try:
            sm.get_secret_value(SecretId=arn, VersionId=token, VersionStage="AWSPENDING")
        except sm.exceptions.ResourceNotFoundException:
            new_pass = _random_password()
            new_dsn = _replace_password(_current_dsn(sm, arn), new_pass)
            sm.put_secret_value(
                SecretId=arn,
                ClientRequestToken=token,
                SecretString=new_dsn,
                VersionStages=["AWSPENDING"],
            )

    elif step == "setSecret":
        pending_dsn = _pending_dsn(sm, arn, token)
        parsed = _parse(pending_dsn)
        _run_alter_role(_current_dsn(sm, arn), parsed.username, parsed.password)

    elif step == "testSecret":
        _test_connect(_pending_dsn(sm, arn, token))

    elif step == "finishSecret":
        meta = sm.describe_secret(SecretId=arn)
        cur_ver = next(
            v for v, stages in meta["VersionIdsToStages"].items()
            if "AWSCURRENT" in stages
        )
        if cur_ver != token:
            sm.update_secret_version_stage(
                SecretId=arn,
                VersionStage="AWSCURRENT",
                MoveToVersionId=token,
                RemoveFromVersionId=cur_ver,
            )


def _parse(dsn):
    return urllib.parse.urlparse(dsn)


def _random_password():
    # Alphanumeric only — no special chars that require URL-encoding in DSN strings
    alphabet = string.ascii_letters + string.digits
    return "".join(secrets.choice(alphabet) for _ in range(32))


def _replace_password(dsn, new_password):
    parsed = urllib.parse.urlparse(dsn)
    new_netloc = f"{parsed.username}:{new_password}@{parsed.hostname}:{parsed.port}"
    return parsed._replace(netloc=new_netloc).geturl()


def _current_dsn(sm, arn):
    return sm.get_secret_value(SecretId=arn, VersionStage="AWSCURRENT")["SecretString"]


def _pending_dsn(sm, arn, token):
    return sm.get_secret_value(SecretId=arn, VersionId=token, VersionStage="AWSPENDING")["SecretString"]


def _run_alter_role(current_dsn, username, new_password):
    # Connect using current credentials and change the role's own password.
    # Both app_xxx and admin_xxx users have permission to ALTER ROLE self.
    # username and new_password come from our own DSN; new_password is alphanumeric-only.
    parsed = _parse(current_dsn)
    db = parsed.path.lstrip("/")
    conn = pg8000.native.Connection(
        host=parsed.hostname,
        port=parsed.port or 5432,
        database=db,
        user=parsed.username,
        password=parsed.password,
    )
    try:
        conn.run(f"ALTER ROLE \"{username}\" WITH PASSWORD '{new_password}'")
    finally:
        conn.close()


def _test_connect(dsn):
    parsed = _parse(dsn)
    db = parsed.path.lstrip("/")
    conn = pg8000.native.Connection(
        host=parsed.hostname,
        port=parsed.port or 5432,
        database=db,
        user=parsed.username,
        password=parsed.password,
    )
    try:
        conn.run("SELECT 1")
    finally:
        conn.close()
