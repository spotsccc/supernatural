#!/usr/bin/env python3
"""Прогоны баланса: несколько забегов одновременно и таблица итогов.

  GODOT=/путь/к/godot python3 tests/balance/run_balance.py --seeds 1-10 --out /tmp/balance

Чётные зёрна получают голема, нечётные банши. Готовые журналы в --out не считаются заново.
Порт у всех один, поэтому каждому забегу нужна своя сеть: unshare -rn (Linux).
"""
import argparse, json, os, pathlib, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parents[2]


def seeds(text):
    first, _, last = text.partition("-")
    return list(range(int(first), int(last or first) + 1))


def play(seed, out):
    log = out / f"{seed}.log"
    if not (log.exists() and "ИТОГ" in log.read_text()):
        enemy = "ghost" if seed % 2 else "golem"
        env = dict(os.environ, XDG_DATA_HOME=str(out / f"data{seed}"))
        with open(log, "w") as file:
            subprocess.run(
                ["unshare", "-rn", os.environ.get("GODOT", "godot"), "--headless", "--fixed-fps", "60", "--path", str(ROOT),
                 "res://tests/balance/balance_run.tscn", "--", f"seed={seed}", f"enemy={enemy}", "verbose"],
                stdout=file, stderr=subprocess.STDOUT, env=env, timeout=1500)
    lines = [line for line in log.read_text().splitlines() if line.startswith("ИТОГ ")]
    return json.loads(lines[0][5:]) if lines else {"seed": seed, "outcome": "СБОЙ"}


def row(r):
    if "walkers" not in r:
        return f"| {r['seed']} | {r['outcome']} |"
    shots = lambda key: "/".join(str(r[key].get(gun, 0)) for gun in ("revolver", "shotgun", "rifle"))
    had = r.get("ammo_at_night", {})
    ammo = "/".join(str(had.get(gun, 0)) for gun in ("revolver", "shotgun", "rifle"))
    out = r["out_of_ammo"]
    zombies = [w for w in r["walkers"] if w[0] == "zombie"]
    end = {"VICTORY": "победа", "DEFEAT": f"поражение ({r.get('reason', '')})"}.get(r["outcome"], r["outcome"])
    return (f"| {r['seed']} | {'банши' if r['enemy'] == 'GHOST' else 'голем'} | {end} | {r.get('night_time', 0):.0f} | {r['day_length'] / 60:.1f} | {(r['day_length'] + r['night_time']) / 60:.1f} "
            f"| {r.get('houses', 0)} | {shots('day_shots')} | {ammo} | {shots('night_shots')} "
            f"| {'хватило' if out < 0 else f'{out:.0f}'} | {r['day_kills']} | {r['night_kills']} "
            f"| {'да' if r['strong_killed'] else 'нет'} | {len(r['downs'])}/{r['revives']}/{len(r['deaths'])} "
            f"| {'·'.join(str(c) for c in r['candles'] + [r.get('candles_now', '')])} "
            f"| {len(zombies)} |")


HEAD = ("| Зерно | Враг | Исход | Секунда ночи | День, мин | Всего, мин | Домов | Выстрелы днём | Патроны к ночи | Выстрелы ночью | Кончились, с "
        "| Убито днём | Убито ночью | Сильный убит | Упали/подняли/умерли | Свечи по волнам | Зомби ночью |\n" + "|---" * 17 + "|")


def walks(reports):
    """Сколько секунд обычный враг идёт от края карты до зала."""
    for kind in ("zombie", "ghoul"):
        took = sorted(w[3] - w[2] for r in reports for w in r.get("walkers", []) if w[0] == kind and w[2] > 0.1 and w[3] > 0)
        if took:
            print(f"{kind}: дошли {len(took)}, дорога {took[0]:.0f}–{took[-1]:.0f} с, медиана {took[len(took) // 2]:.0f} с")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--seeds", default="1-10")
    parser.add_argument("--out", default="/tmp/balance")
    parser.add_argument("--jobs", type=int, default=3)
    args = parser.parse_args()
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(args.jobs) as pool:
        reports = list(pool.map(lambda seed: play(seed, out), seeds(args.seeds)))
    print(HEAD)
    for report in reports:
        print(row(report))
    print(f"\nПобед: {sum(r['outcome'] == 'VICTORY' for r in reports)} из {len(reports)}")
    walks(reports)
