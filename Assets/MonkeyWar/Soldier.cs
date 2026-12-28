using UnityEngine;

namespace MonkeyWar
{
    public enum Team { Black, White }

    /// <summary>Health and hit shapes shared by you and the bots.</summary>
    public abstract class Soldier : MonoBehaviour
    {
        public const float MaxHealth = 100f;
        const float SpawnProtection = 1.5f;
        const float HealDelay = 6f;
        const float HealPerSecond = 15f;

        public Team Team { get; protected set; }
        public float Health { get; private set; }
        public bool Alive { get { return Health > 0f; } }
        protected float DiedAt { get; private set; }

        float lastHurt;
        float protectedUntil;

        public abstract Vector3 HeadPosition { get; }
        public abstract Vector3 BodyBottom { get; }
        public virtual float HeadRadius { get { return 0.18f; } }
        public virtual float BodyRadius { get { return 0.25f; } }
        public Vector3 BodyTop { get { return HeadPosition + Vector3.down * 0.25f; } }
        public Vector3 Chest { get { return Vector3.Lerp(BodyBottom, BodyTop, 0.6f); } }

        protected void Revive()
        {
            Health = MaxHealth;
            protectedUntil = Time.time + SpawnProtection;
        }

        protected void Heal()
        {
            if (Alive && Health < MaxHealth && Time.time > lastHurt + HealDelay)
                Health = Mathf.Min(MaxHealth, Health + HealPerSecond * Time.deltaTime);
        }

        public void Hurt(float damage, Soldier attacker)
        {
            if (!Alive || attacker.Team == Team || Time.time < protectedUntil || !WarGame.Instance.Playing) return;
            Health = Mathf.Max(0f, Health - damage);
            lastHurt = Time.time;
            if (Alive)
            {
                OnHurt();
                return;
            }
            DiedAt = Time.time;
            OnDied();
            WarGame.Instance.AddPoint(attacker.Team);
        }

        protected virtual void OnHurt() { }
        protected abstract void OnDied();

        /// <summary>Back to full health at the team's base.</summary>
        public abstract void Spawn();
    }
}
