#!/usr/bin/env python3
"""Produce one message to Kafka using SASL/SCRAM (port 9094).

Requires: pip install confluent-kafka

Usage:
  python scripts/kafka-scram-produce.py
  python scripts/kafka-scram-produce.py --user demo --password DemoPass123 --topic demo-events
"""
from __future__ import annotations

import argparse
import sys


def main() -> int:
    parser = argparse.ArgumentParser(description="SASL/SCRAM Kafka produce test")
    parser.add_argument("--bootstrap", default="127.0.0.1:9094")
    parser.add_argument("--user", default="demo")
    parser.add_argument("--password", default="DemoPass123")
    parser.add_argument("--topic", default="demo-events")
    parser.add_argument("--message", default="hello from kafka-scram-produce.py")
    parser.add_argument("--mechanism", default="SCRAM-SHA-256")
    args = parser.parse_args()

    try:
        from confluent_kafka import Producer
    except ImportError:
        print("Install confluent-kafka first:  pip install confluent-kafka", file=sys.stderr)
        return 1

    producer = Producer(
        {
            "bootstrap.servers": args.bootstrap,
            "security.protocol": "SASL_PLAINTEXT",
            "sasl.mechanisms": args.mechanism,
            "sasl.username": args.user,
            "sasl.password": args.password,
        }
    )
    producer.produce(args.topic, args.message.encode("utf-8"))
    producer.flush(10)
    print(f"Sent to {args.topic} via {args.bootstrap} as user '{args.user}'")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
