# TP4 — Réponses

## 1. Les deux situations que détecte le déclencheur split-brain

Expression : `last(/n1/cluster.vip.local)+last(/n2/cluster.vip.local)<>1`

Normalement, un seul nœud porte la VIP, donc la somme vaut **1**. Le déclencheur se lève dans deux cas :

1. **La somme vaut 0 : aucun nœud n'a la VIP.** Le site est coupé pour les clients. C'est ce que j'ai vu pendant mon test avec `pcs resource disable oreade_web`.
2. **La somme vaut 2 : les deux nœuds ont la VIP en même temps.** C'est le vrai split-brain. Les nœuds ne se voient plus, chacun croit que l'autre est mort et prend la VIP. Les clients tombent tantôt sur l'un, tantôt sur l'autre, et les données peuvent devenir incohérentes.

## 2. La différence entre `enabled` de l'agent et `enabled` de nginx

- **L'agent Zabbix est `enabled`** sur n1 et n2. Il ne dépend pas du cluster : il doit tourner tout le temps sur chaque nœud, sinon on ne surveille plus ce nœud.
- **nginx reste `disabled`.** C'est Pacemaker qui décide sur quel nœud nginx tourne, en même temps que la VIP. Si nginx démarrait tout seul au boot, il tournerait aussi sur le nœud qui n'a pas la VIP, et le cluster ne serait plus le seul à décider.

En gros,l'agent est un service local, géré par systemd, alors que nginx est un service du cluster, géré par Pacemaker.
