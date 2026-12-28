using System.Collections.Generic;
using UnityEngine;

namespace MonkeyWar
{
    /// <summary>Flashes, tracers, explosions and sounds. Shapes are reused to stay smooth on a headset.</summary>
    public class Effects : MonoBehaviour
    {
        public static Effects Instance { get; private set; }

        const int Rate = 22050;
        const int Voices = 16;

        class Item
        {
            public MeshRenderer renderer;
            public Vector3 from, to;
            public float born, life;
        }

        readonly List<Item> live = new List<Item>();
        readonly Stack<Item> spareBalls = new Stack<Item>();
        readonly Stack<Item> spareBoxes = new Stack<Item>();
        readonly AudioClip[] shots = new AudioClip[3];
        AudioSource[] voices;
        AudioClip boom, click, hurt;
        int nextVoice;

        void Awake()
        {
            Instance = this;
            shots[(int)WeaponKind.Pistol] = Noise("Pistol", 0.22f, 26f, 190f, 0.6f);
            shots[(int)WeaponKind.AR] = Noise("AR", 0.15f, 34f, 140f, 0.5f);
            shots[(int)WeaponKind.RPG] = Noise("RPG", 0.7f, 6f, 70f, 0.25f);
            boom = Noise("Explosion", 1.3f, 4f, 45f, 0.12f);
            click = Noise("Click", 0.05f, 90f, 900f, 0.4f);
            hurt = Noise("Hurt", 0.18f, 18f, 110f, 0.08f);

            voices = new AudioSource[Voices];
            for (int i = 0; i < Voices; i++)
            {
                var voice = new GameObject("Voice").AddComponent<AudioSource>();
                voice.transform.SetParent(transform, false);
                voice.playOnAwake = false;
                voice.spatialBlend = 1f;
                voice.minDistance = 2f;
                voice.maxDistance = 60f;
                voices[i] = voice;
            }
        }

        // A burst of noise mixed with a falling tone. "bright" near 1 is a crack, near 0 a rumble.
        static AudioClip Noise(string name, float seconds, float fade, float pitch, float bright)
        {
            var random = new System.Random(name.Length * 7919);
            var samples = new float[(int)(seconds * Rate)];
            float smooth = 0f, phase = 0f;
            for (int i = 0; i < samples.Length; i++)
            {
                float t = i / (float)Rate;
                smooth += ((float)random.NextDouble() * 2f - 1f - smooth) * bright;
                phase += 2f * Mathf.PI * pitch * Mathf.Exp(-t * 6f) / Rate;
                float level = Mathf.Exp(-t * fade) * (1f - i / (float)samples.Length);
                samples[i] = Mathf.Clamp((smooth * 1.2f + Mathf.Sin(phase) * 0.7f) * level, -1f, 1f);
            }
            AudioClip clip = AudioClip.Create(name, samples.Length, 1, Rate, false);
            clip.SetData(samples, 0);
            return clip;
        }

        void Play(AudioClip clip, Vector3 position, float volume)
        {
            AudioSource voice = voices[nextVoice];
            nextVoice = (nextVoice + 1) % Voices;
            voice.transform.position = position;
            voice.clip = clip;
            voice.volume = volume;
            voice.pitch = Random.Range(0.94f, 1.06f);
            voice.Play();
        }

        public void Click(Vector3 position) { Play(click, position, 0.6f); }
        public void Ouch(Vector3 position) { Play(hurt, position, 0.8f); }

        public void Shot(WeaponKind kind, Vector3 position)
        {
            Play(shots[(int)kind], position, 0.7f);
            Ball(Paint.Flash, position, 0.12f, 0.02f, 0.06f);
        }

        public void Tracer(Vector3 from, Vector3 to)
        {
            Vector3 path = to - from;
            if (path.sqrMagnitude < 0.01f) return;
            Item item = Take(spareBoxes, PrimitiveType.Cube, Paint.Tracer);
            Transform t = item.renderer.transform;
            t.position = (from + to) * 0.5f;
            t.rotation = Quaternion.LookRotation(path);
            Animate(item, new Vector3(0.015f, 0.015f, path.magnitude), new Vector3(0f, 0f, path.magnitude), 0.07f);
        }

        public void Spark(Vector3 position) { Ball(Paint.Flash, position, 0.1f, 0f, 0.12f); }
        public void Puff(Vector3 position) { Ball(Paint.Smoke, position, 0.16f, 0f, 0.5f); }

        public void Explosion(Vector3 center, float radius)
        {
            Play(boom, center, 1f);
            Ball(Paint.Flash, center, radius * 0.7f, 0f, 0.12f);
            for (int i = 0; i < 10; i++)
            {
                Vector3 offset = Random.onUnitSphere * radius * 0.35f;
                offset.y = Mathf.Abs(offset.y);
                Ball(i % 2 == 0 ? Paint.Fire : Paint.Smoke, center + offset,
                    radius * Random.Range(0.25f, 0.45f), 0f, Random.Range(0.3f, 0.7f));
            }
        }

        void Ball(Paint paint, Vector3 position, float startSize, float endSize, float life)
        {
            Item item = Take(spareBalls, PrimitiveType.Sphere, paint);
            item.renderer.transform.position = position;
            Animate(item, Vector3.one * startSize, Vector3.one * endSize, life);
        }

        Item Take(Stack<Item> spares, PrimitiveType shape, Paint paint)
        {
            Item item = spares.Count > 0 ? spares.Pop()
                : new Item { renderer = Models.Shape(transform, shape, paint) };
            item.renderer.sharedMaterial = Models.MaterialFor(paint);
            item.renderer.gameObject.SetActive(true);
            return item;
        }

        void Animate(Item item, Vector3 from, Vector3 to, float life)
        {
            item.from = from;
            item.to = to;
            item.life = life;
            item.born = Time.time;
            item.renderer.transform.localScale = from;
            live.Add(item);
        }

        void Update()
        {
            for (int i = live.Count - 1; i >= 0; i--)
            {
                Item item = live[i];
                float age = (Time.time - item.born) / item.life;
                if (age < 1f)
                {
                    item.renderer.transform.localScale = Vector3.Lerp(item.from, item.to, age);
                    continue;
                }
                item.renderer.gameObject.SetActive(false);
                bool box = item.renderer.GetComponent<MeshFilter>().sharedMesh == Models.MeshFor(PrimitiveType.Cube);
                (box ? spareBoxes : spareBalls).Push(item);
                live.RemoveAt(i);
            }
        }
    }
}
