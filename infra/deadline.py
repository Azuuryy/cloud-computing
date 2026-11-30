import argparse
import json
import subprocess
from datetime import datetime
from zoneinfo import ZoneInfo


def window(date, prewarm, cooldown):
    paris = ZoneInfo("Europe/Paris")
    start, end = (
        datetime.fromisoformat(f"{date}T{time}").replace(tzinfo=paris)
        for time in (prewarm, cooldown)
    )
    if end <= start:
        raise ValueError("Cooldown must be after prewarm on the deadline day.")
    return start, end


def schedule(name, when, function, role, desired):
    target = json.dumps({
        "Arn": function,
        "RoleArn": role,
        "Input": json.dumps({"desired": desired}),
    })
    subprocess.run([
        "aws", "scheduler", "create-schedule",
        "--name", name,
        "--schedule-expression", f"at({when:%Y-%m-%dT%H:%M:%S})",
        "--schedule-expression-timezone", "Europe/Paris",
        "--flexible-time-window", "Mode=OFF",
        "--target", target,
    ], check=True, stdout=subprocess.DEVNULL)
    print(f"{name}: {when.isoformat()} -> {desired} tasks")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("date")
    parser.add_argument("prewarm")
    parser.add_argument("cooldown")
    parser.add_argument("--group")
    parser.add_argument("--function")
    parser.add_argument("--role")
    args = parser.parse_args()
    start, end = window(args.date, args.prewarm, args.cooldown)
    if args.group:
        schedule(f"{args.group}-prewarm", start, args.function, args.role, 4)
        schedule(f"{args.group}-cooldown", end, args.function, args.role, 2)
    else:
        print(f"{int(start.timestamp())},{int(end.timestamp())}")


if __name__ == "__main__":
    main()
