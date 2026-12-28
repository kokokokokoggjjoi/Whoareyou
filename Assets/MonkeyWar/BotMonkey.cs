using System.Collections.Generic;
using UnityEngine;
using UnityEngine.AI;

namespace MonkeyWar
{
    /// <summary>A computer-controlled monkey: finds the nearest enemy, walks to them and shoots.</summary>
    public class BotMonkey : Soldier
    {
        const float ThinkEvery = 0.25f;
        const float ReactionTime = 0.5f;
        const float AimSpread = 3.5f;       // bigger = worse aim
        const float RespawnSeconds = 4f;
        const float WalkSpeed = 3.2f;
        static readonly Vector3 GunHold = new Vector3(0.2f, 0.72f, 0.38f);

        readonly List<MeshRenderer> fur = new List<MeshRenderer>();
        NavMeshAgent agent;
        Transform model, leftArm, rightArm, leftLeg, rightLeg, gun;
        WeaponState weapon;
        Soldier target;
        bool seesTarget;
        float sawTargetAt, nextThink, nextStrafe, burstEnds, nextBurst, stride;

        public override Vector3 HeadPosition { get { return transform.position + Vector3.up * 1.08f; } }
        public override Vector3 BodyBottom { get { return transform.position + Vector3.up * 0.3f; } }

        public static BotMonkey Create(Team team, WeaponKind kind)
        {
            BotMonkey bot = new GameObject("Monkey " + team + " " + kind).AddComponent<BotMonkey>();
            bot.Team = team;
            bot.weapon = new WeaponState(WeaponStats.Get(kind));
            bot.BuildModel(kind);
            bot.Spawn();
            return bot;
        }

        void BuildModel(WeaponKind kind)
        {
            model = Models.Build("Model", transform, Vector3.zero, Models.MonkeyBody, Team, fur);
            leftArm = Models.Build("Left arm", model, new Vector3(-0.25f, 0.82f, 0f), Models.MonkeyArm, Team, fur);
            rightArm = Models.Build("Right arm", model, new Vector3(0.25f, 0.82f, 0f), Models.MonkeyArm, Team, fur);
            leftLeg = Models.Build("Left leg", model, new Vector3(-0.13f, 0.38f, 0f), Models.MonkeyLeg, Team, fur);
            rightLeg = Models.Build("Right leg", model, new Vector3(0.13f, 0.38f, 0f), Models.MonkeyLeg, Team, fur);
            gun = Models.Build("Gun", model, GunHold, Models.Gun(kind));
            // Reach forward to the grip.
            rightArm.localRotation = Quaternion.FromToRotation(Vector3.down, GunHold - rightArm.localPosition);
        }

        /// <summary>Changes fur to match the new team.</summary>
        public void JoinTeam(Team team)
        {
            Team = team;
            target = null;
            foreach (MeshRenderer piece in fur) piece.sharedMaterial = Models.MaterialFor(Paint.Fur, team);
            Spawn();
        }

        public override void Spawn()
        {
            Vector3 point = WarGame.Instance.SpawnPoint(Team);
            NavMeshHit ground;
            if (NavMesh.SamplePosition(point, out ground, 4f, NavMesh.AllAreas)) point = ground.position;

            // An agent has to be placed on the walkable area before it is switched on.
            if (agent != null) agent.enabled = false;
            transform.position = point;
            transform.rotation = Quaternion.LookRotation(Team == Team.Black ? Vector3.forward : Vector3.back);
            if (agent == null)
            {
                agent = gameObject.AddComponent<NavMeshAgent>();
                agent.radius = 0.35f;
                agent.height = 1.3f;
                agent.speed = WalkSpeed;
                agent.acceleration = 14f;
                agent.angularSpeed = 480f;
            }
            agent.enabled = true;

            model.gameObject.SetActive(true);
            model.localRotation = Quaternion.identity;
            weapon.Refill();
            target = null;
            seesTarget = false;
            nextThink = Time.time + Random.value * ThinkEvery;
            Revive();
        }

        protected override void OnHurt() { Effects.Instance.Ouch(HeadPosition); }

        protected override void OnDied()
        {
            Effects.Instance.Ouch(HeadPosition);
            agent.enabled = false;
            model.localRotation = Quaternion.Euler(-85f, 0f, 0f); // falls onto its back
        }

        void Update()
        {
            if (!Alive)
            {
                float down = Time.time - DiedAt;
                if (down > 1.5f && model.gameObject.activeSelf) model.gameObject.SetActive(false);
                if (down > RespawnSeconds && WarGame.Instance.Playing) Spawn();
                return;
            }

            Heal();
            weapon.Tick(Time.time);
            if (!WarGame.Instance.Playing)
            {
                if (agent.isOnNavMesh) agent.ResetPath();
                Swing();
                return;
            }

            if (Time.time >= nextThink)
            {
                nextThink = Time.time + ThinkEvery;
                Think();
            }
            if (target != null && !target.Alive) { target = null; seesTarget = false; }

            agent.updateRotation = !seesTarget;
            if (seesTarget) AimAndShoot();
            else gun.localRotation = Quaternion.identity;
            Swing();
        }

        void Think()
        {
            Soldier nearest = null, nearestSeen = null;
            float best = float.MaxValue, bestSeen = float.MaxValue;
            foreach (Soldier other in WarGame.Instance.Soldiers)
            {
                if (!other.Alive || other.Team == Team) continue;
                float distance = (other.HeadPosition - HeadPosition).sqrMagnitude;
                if (distance < best) { best = distance; nearest = other; }
                if (distance < bestSeen && Combat.CanSee(HeadPosition, other.Chest)) { bestSeen = distance; nearestSeen = other; }
            }

            Soldier chosen = nearestSeen != null ? nearestSeen : nearest;
            bool sees = nearestSeen != null;
            if (sees && (!seesTarget || chosen != target)) sawTargetAt = Time.time;
            target = chosen;
            seesTarget = sees;
            if (target == null) return;

            if (!sees || Mathf.Sqrt(bestSeen) > weapon.stats.botRange) WalkTo(target.BodyBottom);
            else if (Time.time >= nextStrafe)
            {
                nextStrafe = Time.time + Random.Range(0.8f, 2f);
                Vector2 side = Random.insideUnitCircle * 4f;
                WalkTo(transform.position + new Vector3(side.x, 0f, side.y));
            }
        }

        void WalkTo(Vector3 point)
        {
            NavMeshHit ground;
            if (agent.isOnNavMesh && NavMesh.SamplePosition(point, out ground, 6f, NavMesh.AllAreas))
                agent.SetDestination(ground.position);
        }

        void AimAndShoot()
        {
            Vector3 aimAt = target.Chest;
            // Rockets go for the feet, where the blast catches a target that dodges.
            if (weapon.stats.kind == WeaponKind.RPG) aimAt = target.BodyBottom;

            Vector3 flat = aimAt - transform.position;
            flat.y = 0f;
            if (flat.sqrMagnitude > 0.01f)
                transform.rotation = Quaternion.RotateTowards(transform.rotation, Quaternion.LookRotation(flat), 540f * Time.deltaTime);

            Vector3 origin = transform.position + Vector3.up * 0.9f;
            Vector3 aim = aimAt - origin;
            if (aim.sqrMagnitude < 0.01f) return;
            gun.rotation = Quaternion.LookRotation(aim);

            if (Time.time < sawTargetAt + ReactionTime || Vector3.Angle(transform.forward, flat) > 15f) return;
            // Shooting in bursts gives everyone a chance to move.
            if (Time.time >= nextBurst)
            {
                burstEnds = Time.time + Random.Range(0.4f, 0.9f);
                nextBurst = burstEnds + Random.Range(0.5f, 1.3f);
            }
            if (Time.time > burstEnds || !weapon.TryFire(Time.time, true, true)) return;
            Vector3 muzzle = gun.TransformPoint(Models.Muzzle(weapon.stats.kind));
            Combat.Fire(this, weapon.stats, origin, muzzle, aim, AimSpread);
        }

        void Swing()
        {
            float speed = agent.velocity.magnitude;
            stride += speed * Time.deltaTime * 4.5f;
            float angle = Mathf.Sin(stride) * 35f * Mathf.Clamp01(speed / WalkSpeed);
            leftLeg.localRotation = Quaternion.Euler(angle, 0f, 0f);
            rightLeg.localRotation = Quaternion.Euler(-angle, 0f, 0f);
            leftArm.localRotation = Quaternion.Euler(-angle, 0f, 0f);
        }
    }
}
