# Mon contrôle : « Saurez-vous qu'une bascule a eu lieu cette nuit ? »

## 1. La question et pourquoi elle compte

Une bascule de la VIP se fait toute seule et le site revient en quelques secondes, alors personne ne la voit. Pourtant, elle veut dire qu'un problème a eu lieu (un plantage, un redémarrage). Sans alerte, on peut tourner des jours sur un seul nœud sans le savoir.

## 2. L'élément et le déclencheur

- **Élément** : `cluster.vip.local` sur n1 (agent Zabbix, toutes les 30 s). Il vaut 1 si n1 porte la VIP, sinon 0.
- **Déclencheur** : `Bascule de la VIP detectee (n1 a gagne ou perdu la VIP)`
- **Expression** : `change(/n1/cluster.vip.local)<>0` (la valeur de n1 a changé)
- **Gravité** : Avertissement. Quand l'alerte sonne, le site marche déjà, donc rien n'est urgent la nuit. Il faut juste chercher la cause le lendemain.

## 3. La preuve

Le 18/12 vers 8h24, j'ai lancé `pcs resource move oreade_web n2`, puis `pcs resource clear oreade_web`.

```
2026-12-18 08:24:28 | ops | Problem: Bascule de la VIP detectee (n1 a gagne ou perdu la VIP) | Warning sur n1 - debut 2026.12.18 08:24:28
2026-12-18 08:24:58 | ops | Resolved in 30s: Bascule de la VIP detectee (n1 a gagne ou perdu la VIP) | Resolu sur n1 - fin 2026.12.18 08:24:58
```

## 4. Le risque de faux positif

Une bascule **prévue**  déclenche aussi l'alerte. Pour l'éviter, je mets une **période de maintenance** dans Zabbix pendant l'intervention. Et comme la gravité est basse, un faux positif ne réveille personne.
