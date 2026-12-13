"""Comprueba el índice sin imprimir valores de configuración."""
import hashlib
import re
import subprocess


def git(*args):
    return subprocess.check_output(["git", *args])


def fingerprint(entries):
    # Fija los ejemplos sensibles sin copiar sus valores al código.
    selected = sorted(line for line in entries if re.search(
        r"SECRET|TOKEN|PASSWORD|PASSWD|KEY|SALT|URL|DSN|AUTH", line.split("=")[0]
    ))
    return hashlib.sha256("\n".join(selected).encode()).hexdigest()


allowed = {
}

for path in git("ls-files", "-z").decode().split("\0"):
    if not re.search(r"(\.env|\.dev\.vars)(\.|$)", path.rsplit("/", 1)[-1], re.I):
        continue
    if path not in allowed:
        raise SystemExit("Archivo de entorno no autorizado en Git")
    names, expected = allowed[path]
    entries = [line.strip() for line in git("show", ":" + path).decode().splitlines()
               if line.strip() and not line.strip().startswith("#")]
    keys = [line.partition("=")[0] for line in entries]
    if (any("=" not in line for line in entries) or len(keys) != len(set(keys))
            or set(keys) - set(names) or fingerprint(entries) != expected):
        raise SystemExit("Revisa las variables y valores autorizados en " + path)
