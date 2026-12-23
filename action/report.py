#!/usr/bin/env python3
"""Reads one value out of a waxen JSON report for the GitHub Action."""

import json
import re
import sys


def escaped(text):
    return re.sub(r"([\\`*_\[\]<>|#])", r"\\\1", text)


def summary(report):
    """The same Markdown as `waxen --share`, without checking the file again."""
    verdict = report["verdict"]
    environment = report["environment"]
    subject = f"**{escaped(verdict['name'])}**"
    container = report["target"]["inputPath"].rstrip("/").split("/")[-1]
    if report.get("container") and container != verdict["name"]:
        subject += f" (inside {escaped(container)})"
    lines = [f"### waxen: {verdict['headline']}", "", subject, "", escaped(verdict["explanation"]), ""]
    lines.append(f"- **Verdict:** `{verdict['kind']}`")
    lines += [f"- **{fact['label']}:** {escaped(fact['value'])}" for fact in verdict["facts"]]
    if verdict.get("findingID"):
        lines.append(f"- **Finding:** `{verdict['findingID']}`")
    if verdict.get("developerFix") and verdict["kind"] != "trusted":
        lines += ["", f"**For the developer:** {verdict['developerFix']}"]
    lines += ["", f"<sub>waxen {report['toolVersion']} · macOS {environment['operatingSystem']} · {environment['hostArchitecture']}</sub>"]
    return "\n".join(lines)


def main():
    wanted, path = sys.argv[1:]
    try:
        with open(path, encoding="utf-8") as handle:
            report = json.load(handle)
        if wanted == "launch-status":
            print(report.get("launchStatus") or "")
        elif wanted == "verdict":
            print(report["verdict"]["kind"])
        else:
            sys.stdout.buffer.write((summary(report) + "\n").encode("utf-8"))
    except (OSError, ValueError, KeyError, TypeError):
        pass  # An older waxen or no report: the caller sees an empty answer.


if __name__ == "__main__":
    main()
