import subprocess

from flask import Blueprint, request

bp = Blueprint("assistant", __name__)

ALLOWED_COMMANDS = {"uptime": ["uptime"], "disk": ["df", "-h"]}

SYSTEM_PROMPT = "You are the support assistant for the storefront. Be brief."


def run_shell(command):
    return subprocess.run(command, shell=True, capture_output=True, text=True).stdout


def run_allowed(name):
    argv = ALLOWED_COMMANDS.get(name)
    if argv is None:
        return "command not allowed"
    return subprocess.run(argv, shell=False, capture_output=True, text=True, timeout=10).stdout


@bp.post("/assist")
def assist():
    ticket_text = request.get_json()["ticket"]
    messages = [{"role": "system", "content": SYSTEM_PROMPT + "\nTicket:\n" + ticket_text}]
    tools = {"shell": run_shell}
    return ask_model(messages, tools)


@bp.post("/assist/safe")
def assist_safe():
    ticket_text = request.get_json()["ticket"]
    messages = [
        {"role": "system", "content": SYSTEM_PROMPT},
        {"role": "user", "content": "<ticket>\n" + ticket_text + "\n</ticket>"},
    ]
    tools = {"run": run_allowed}
    return ask_model(messages, tools)


def ask_model(messages, tools):
    raise NotImplementedError
