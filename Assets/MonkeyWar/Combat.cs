using UnityEngine;

namespace MonkeyWar
{
    public static class Combat
    {
        public const int WorldMask = 1; // the Default layer, which your map is on

        public static bool CanSee(Vector3 from, Vector3 to)
        {
            return !Physics.Linecast(from, to, WorldMask, QueryTriggerInteraction.Ignore);
        }

        /// <summary>
        /// origin is the hand, which can't be inside a wall. muzzle is only where the flash
        /// and tracer appear, so poking a barrel through a wall doesn't let you shoot through it.
        /// </summary>
        public static void Fire(Soldier shooter, WeaponStats weapon, Vector3 origin, Vector3 muzzle,
            Vector3 direction, float extraSpread = 0f)
        {
            direction = Spread(direction.normalized, weapon.spreadDegrees + extraSpread);
            Effects.Instance.Shot(weapon.kind, muzzle);

            if (weapon.rocketSpeed > 0f)
            {
                Rocket.Launch(shooter, weapon, CanSee(origin, muzzle) ? muzzle : origin, direction);
                return;
            }

            bool head;
            float distance;
            Soldier victim = Trace(shooter, origin, direction, weapon.range, out distance, out head);
            Vector3 end = origin + direction * distance;
            Effects.Instance.Tracer(muzzle, end);
            if (victim != null) victim.Hurt(weapon.damage * (head ? weapon.headshotMultiplier : 1f), shooter);
            if (distance < weapon.range) Effects.Instance.Spark(end);
        }

        /// <summary>The first enemy on the line, or null. distance stops at walls either way.</summary>
        public static Soldier Trace(Soldier shooter, Vector3 origin, Vector3 direction, float range,
            out float distance, out bool head)
        {
            RaycastHit wall;
            distance = Physics.Raycast(origin, direction, out wall, range, WorldMask, QueryTriggerInteraction.Ignore)
                ? wall.distance : range;
            head = false;
            Soldier victim = null;
            foreach (Soldier other in WarGame.Instance.Soldiers)
            {
                if (!other.Alive || other.Team == shooter.Team) continue;
                float body = HitMath.RayBody(origin, direction, other.BodyBottom, other.BodyTop, other.BodyRadius);
                if (body >= 0f && body < distance)
                {
                    distance = body;
                    victim = other;
                    head = false;
                }
                float skull = HitMath.RaySphere(origin, direction, other.HeadPosition, other.HeadRadius);
                if (skull >= 0f && skull < distance)
                {
                    distance = skull;
                    victim = other;
                    head = true;
                }
            }
            return victim;
        }

        public static void Explode(Soldier shooter, WeaponStats weapon, Vector3 center)
        {
            Effects.Instance.Explosion(center, weapon.blastRadius);
            foreach (Soldier other in WarGame.Instance.Soldiers)
            {
                float distance = Mathf.Max(0f, Vector3.Distance(center, other.Chest) - other.BodyRadius);
                float damage = HitMath.BlastDamage(weapon.damage, distance, weapon.blastRadius);
                if (damage > 0f && (CanSee(center, other.Chest) || CanSee(center, other.HeadPosition)))
                    other.Hurt(damage, shooter);
            }
        }

        static Vector3 Spread(Vector3 direction, float degrees)
        {
            if (degrees <= 0f) return direction;
            Vector2 offset = Random.insideUnitCircle * degrees;
            return Quaternion.LookRotation(direction) * Quaternion.Euler(offset.x, offset.y, 0f) * Vector3.forward;
        }
    }
}
