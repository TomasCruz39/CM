#!/usr/bin/env python3
"""Resume os ensaios repetidos do ponto 6. Requer SciPy."""

import argparse
import json
from math import sqrt
from pathlib import Path
from statistics import mean, stdev

from scipy.stats import t as student


ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "evidencias/medicoes/p06_repeticoes.jsonl"
SERVICES = {"upf": "UPF", "smf": "SMF", "amf": "AMF", "nrf": "NRF", "mongodb": "MongoDB"}


def first_event(events, name, predicate=lambda value: True):
    return next(
        (event for event in events if event["evento"] == name and predicate(event["valor"])),
        None,
    )


def measure_trial(trial):
    initial = trial["eventos"]
    injection = first_event(initial, "injecao")["t"]
    old_pid = first_event(initial, "nms_antes_da_falha")["valor"]["pid"]
    events = [event for event in initial if event["t"] >= injection]

    def elapsed(event):
        return None if event is None else event["t"] - injection

    api_down = first_event(events, "nms_api", lambda status: not status["active"])
    interface_down = first_event(events, "nms_interface", lambda status: not status["active"])
    process_down = first_event(events, "systemd", lambda status: not status["active"])
    process_up = first_event(
        events, "systemd", lambda status: status["active"] and status["pid"] != old_pid
    )

    ran_restart = first_event(events, "reinicio_manual_ran", bool)
    ping_loss = first_event(events, "ping_existente", lambda value: value == "sem_resposta")
    if ping_loss and ran_restart and ping_loss["t"] >= ran_restart["t"]:
        ping_loss = None

    recovery = None
    if ping_loss:
        after_loss = [event for event in events if event["t"] > ping_loss["t"]]
        for event in after_loss:
            ping_answered = event["evento"] == "ping_existente" and event["valor"] == "resposta"
            manual_check_answered = event["evento"] in (
                "ran_resposta_apos_reinicio", "ran_resposta_apos_reinicio_core"
            ) and event["valor"] is True
            if ping_answered or manual_check_answered:
                recovery = event
                break

    new_ue = first_event(events, "novo_ue_antes_repor_servico") or first_event(events, "novo_ue")
    ping_after_process = None
    if recovery and process_up:
        ping_after_process = recovery["t"] - process_up["t"]
    return {
        "api": elapsed(api_down),
        "api_sem_resposta": first_event(events, "nms_api_sem_resposta") is not None,
        "interface": elapsed(interface_down),
        "interface_disponivel": (
            first_event(initial, "websocket", lambda value: value == "ligado") is not None
            and first_event(initial, "websocket_erro") is None
            and first_event(initial, "nms_interface") is not None
        ),
        "processo_inativo": elapsed(process_down),
        "servico": elapsed(process_up),
        "start_systemd": first_event(events, "start_systemd") is not None,
        "corte": ping_loss is not None,
        "ping": elapsed(recovery),
        "ping_apos_processo": ping_after_process,
        "registo": new_ue["valor"]["registo"],
        "pdu": new_ue["valor"]["pdu"],
        "reinicio_ran": ran_restart is not None,
        "reinicio_core": first_event(events, "reinicio_manual_core") is not None,
        "n2": elapsed(first_event(events, "gnbs_apos_reinicio_ran", lambda count: count == 1)),
    }


def describe(trials, metric):
    values = [trial[metric] for trial in trials if trial[metric] is not None]
    if len(values) < 2:
        return "—" if not values else f"{values[0]:.2f} (n=1)".replace(".", ",")
    average = mean(values)
    deviation = stdev(values)
    margin = student.ppf(0.975, len(values) - 1) * deviation / sqrt(len(values))
    summary = f"{average:.2f} ± {margin:.2f} (DP {deviation:.2f}, n={len(values)})"
    return summary.replace(".", ",")


def count(trials, metric):
    return sum(bool(trial[metric]) for trial in trials)


def render(groups):
    all_trials = [trial for _, trials in groups for trial in trials]
    total_trials = len(all_trials)
    print("# Ponto 6 — Estatística das falhas")
    print()
    print(f"Amostra de {total_trials} ensaios. Cada célula com tempos "
          "mostra a média ± a meia largura do IC de 95 %, o desvio-padrão (DP) e o número de "
          "observações (n). Os tempos estão em segundos e o IC usa a distribuição t de Student. "
          "Os intervalos são aproximados e descrevem a incerteza nesta VM.")
    print()
    print("O relógio começa no pedido de paragem ou no envio do sinal. Para repor o serviço nos "
          "ensaios que precisaram de *Start*, esperámos cerca de 7 s. Esse tempo está incluído.")
    print()
    print("## Deteção e reposição do processo")
    print()
    print("| Ensaio | Inativo no systemd | Inativo na API | Inativo em Services | "
          "Ativo no systemd com novo PID |")
    print("|---|---|---|---|---|")
    for label, trials in groups:
        print(f"| {label} | {describe(trials, 'processo_inativo')} | {describe(trials, 'api')} | "
              f"{describe(trials, 'interface')} | {describe(trials, 'servico')} |")
    print()
    detected_api = sum(trial["api"] is not None for trial in all_trials)
    detected_interface = sum(trial["interface"] is not None for trial in all_trials)
    print(f"A API mostrou o serviço inativo em {detected_api}/{total_trials} ensaios. "
          f"As atualizações de **Services** mostraram esse estado em {detected_interface}/{total_trials}.")
    print()
    print("O n das colunas de deteção indica em quantos ensaios apareceu o estado inativo. "
          "Um travessão indica que o evento ficou por observar. Houve pelo menos uma consulta "
          "à API sem estado utilizável em "
          f"{count(all_trials, 'api_sem_resposta')}/{total_trials} ensaios. "
          "O WebSocket manteve-se ligado e recebeu estados do serviço em "
          f"{count(all_trials, 'interface_disponivel')} dos "
          f"{total_trials} ensaios.")
    print()
    print("## Tráfego e registo dos UEs")
    print()
    print("| Ensaio | Corte do ping | Primeira resposta após o corte | Do processo ativo à resposta | "
          "Registo do UE novo | "
          "PDU do UE novo | Start via systemd | Relançamento do gNB/UE | Reinício do core |")
    print("|---|---:|---|---|---:|---:|---:|---:|---:|")
    for label, trials in groups:
        total = len(trials)
        print(f"| {label} | {count(trials, 'corte')}/{total} | {describe(trials, 'ping')} | "
              f"{describe(trials, 'ping_apos_processo')} | "
              f"{count(trials, 'registo')}/{total} | {count(trials, 'pdu')}/{total} | "
              f"{count(trials, 'start_systemd')}/{total} | "
              f"{count(trials, 'reinicio_ran')}/{total} | {count(trials, 'reinicio_core')}/{total} |")
    print()
    outages = count(all_trials, "corte")
    responses = sum(trial["ping"] is not None for trial in all_trials)
    print("O tempo da primeira resposta é relativo ao início da falha. A média usa os ensaios "
          "em que houve corte observado e uma resposta posterior. A diferença para o instante "
          "em que o processo ficou ativo é calculada dentro de cada ensaio. "
          "Contámos um corte quando faltou pelo menos uma resposta ao ping antes de relançar "
          f"o gNB. Chegou uma nova resposta em {responses}/{outages} dos ensaios com corte. "
          "O registo e a PDU do UE novo foram lidos antes do *Start* manual ou no fim da janela, "
          "após reinício automático.")
    print()
    print("## Reposição de N2 após falha do AMF")
    print()
    print("O gNB e o UE foram relançados quando o AMF voltou e continuava sem gNB ligado. "
          "O tempo termina na consulta em que o gNB volta a aparecer, já com o ping confirmado.")
    print()
    print("| Ensaio | gNB ligado após relançamento |")
    print("|---|---|")
    for label, trials in groups:
        if label.startswith("AMF"):
            print(f"| {label} | {describe(trials, 'n2')} |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dados", nargs="?", type=Path, default=DATA)
    args = parser.parse_args()
    groups = {(service, method): [] for service in SERVICES for method in ("nms", "kill")}
    seen = set()
    for line in args.dados.read_text(encoding="utf-8").splitlines():
        trial = json.loads(line)
        condition = trial["servico"], trial["metodo"]
        replicate = trial["bloco"], condition
        if replicate in seen:
            raise ValueError(f"Ensaio repetido no bloco {replicate[0]} para {condition}")
        seen.add(replicate)
        groups[condition].append(measure_trial(trial))
    modes = {"nms": "NMS", "kill": "sinal"}
    render([(f"{SERVICES[service]} · {modes[method]}", trials)
            for (service, method), trials in groups.items() if trials])


if __name__ == "__main__":
    main()
