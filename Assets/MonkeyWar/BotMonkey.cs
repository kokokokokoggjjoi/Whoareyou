using UnityEngine;
using UnityEngine.AI;

namespace MonkeyWar
{
    /// <summary>A computer-controlled monkey: finds the nearest enemy, runs to them and shoots.</summary>
    public class BotMonkey : Soldier
    {
        const float ThinkEvery = 0.25f;
        const float ReactionTime = 0.5f;
        const float AimSpread = 3.5f;       // bigger = worse aim
        const float RespawnSeconds = 4f;
        const float RunSpeed = 4f;
        static readonly Vector3 GunHold = new Vector3(0.17f, 0.54f, 0.4f);

        NavMeshAgent agent;
        Transform model, gun;
        ApeRig rig;
        WeaponState weapon;
        Soldier target;
        bool seesTarget;
        float sawTargetAt, nextThink, nextStrafe, burstEnds, nextBurst, stride;

        public override Vector3 HeadPosition { get { return transform.position + Vector3.up * 0.8f; } }
        public override Vector3 BodyBottom { get { return transform.position + Vector3.up * 0.35f; } }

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
            model = new GameObject("Model").transform;
            model.SetParent(transform, false);
            rig = new ApeRig(WarGame.Instance.ApeModel, model);
            ApeSkin.Wear(rig.Model, Team);
            gun = Models.Build("Gun", model, GunHold, Models.Gun(kind));
        }

        /// <summary>Changes textures to match the new team.</summary>
        public void JoinTeam(Team team)
        {
            Team = team;
            ApeSkin.Wear(rig.Model, team);
            Spawn();
        }

        public override void Spawn()
        {
            Vector3 point = WarGame.Instance.SpawnPoint(Team);

            // An agent has to be placed on the walkable area before it is switched on.
            if (agent != null) agent.enabled = false;
            transform.position = point;
            transform.rotation = Quaternion.LookRotation(Team == Team.Black ? Vector3.forward : Vector3.back);
            if (agent == null)
            {
                agent = gameObject.AddComponent<NavMeshAgent>();
                agent.radius = 0.35f;
                agent.height = 1f;
                agent.speed = RunSpeed;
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
            model.localPosition = Vector3.up * 0.2f;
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

            Vector3 origin = transform.position + Vector3.up * 0.65f;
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

        // Apes have no legs, so they run on the hand that isn't holding the gun.
        void Swing()
        {
            float speed = agent.enabled ? agent.velocity.magnitude : 0f;
            float effort = Mathf.Clamp01(speed / RunSpeed);
            stride += speed * Time.deltaTime * 3.2f;

            // Forward through the air, then back along the ground.
            float lift = Mathf.Max(0f, Mathf.Sin(stride));
            rig.LeftHand(new Vector3(-0.3f, 0.07f + lift * 0.22f * effort, 0.1f + Mathf.Cos(stride) * 0.3f * effort));

            Vector3 aim = model.InverseTransformDirection(gun.forward);
            Vector3 side = Vector3.Cross(Vector3.up, aim);
            rig.RightHand(GunHold - aim * 0.07f, aim, side);
            model.localPosition = Vector3.up * (lift * 0.06f * effort);
        }
    }
}
