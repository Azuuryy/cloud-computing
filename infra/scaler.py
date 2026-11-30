import json
import os
import time

import boto3

ecs = boto3.client("ecs")


def handler(event, context):
    cluster, service = os.environ["CLUSTER"], os.environ["SERVICE"]
    minimum, maximum = int(os.environ["MIN"]), int(os.environ["MAX"])
    active = int(os.environ["PREWARM_START"]) <= time.time() < int(os.environ["PREWARM_END"])
    current = ecs.describe_services(cluster=cluster, services=[service])["services"][0]["desiredCount"]

    if "Records" in event:
        state = json.loads(event["Records"][0]["Sns"]["Message"])["NewStateValue"]
        desired = {"ALARM": current + 1, "OK": current - 1}.get(state, current)
        source = f"alarm:{state}"
    else:
        desired = int(event["desired"])
        source = "schedule/direct"

    desired = max(maximum if active else minimum, min(maximum, desired))
    if desired != current:
        ecs.update_service(cluster=cluster, service=service, desiredCount=desired)
    print(f"{service}: {current} -> {desired} ({source})")
    return {"from": current, "to": desired, "source": source, "prewarm": active}
