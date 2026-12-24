"""Aggregate finite numeric samples in their original units."""
import math
import statistics


def summarize(samples):
    values = sorted(samples)
    if not values:
        return None
    return {
        **{f"p{p}": values[math.ceil(len(values) * p / 100) - 1] for p in (50, 95, 99)},
        "mean": statistics.mean(values),
        "max": values[-1],
        "count": len(values),
    }


def throughput(byte_count, duration_seconds):
    if byte_count is None or duration_seconds is None or duration_seconds <= 0:
        return None
    return byte_count / duration_seconds
