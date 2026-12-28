using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.XR;

namespace MonkeyWar
{
    /// <summary>
    /// You. Right trigger shoots, B changes gun, left trigger reloads, Y changes team.
    /// A (restart), X (change animal) and the right stick (turn) still do what they always did.
    /// </summary>
    public class PlayerSoldier : Soldier
    {
        const float RespawnSeconds = 4f, HelpSeconds = 12f, EyeHeight = 1.5f;
        const float TriggerDown = 0.55f, TriggerUp = 0.35f;

        Transform head, gunHand, gunController, wrist;
        Camera view;
        Color sky;
        InputAction trigger, change, reload, swapTeam, aim;
        readonly WeaponState[] weapons = new WeaponState[3];
        readonly GameObject[] guns = new GameObject[3];
        GameObject loadedRocket;
        TextMesh ammoText, wristText, message;
        int current = (int)WeaponKind.AR;
        bool triggerHeld, reloadHeld;
        float redUntil, helpUntil;

        public override Vector3 HeadPosition { get { return head.position; } }
        public override Vector3 BodyBottom { get { return head.position + Vector3.down * 0.55f; } }
        public override float HeadRadius { get { return 0.16f; } }
        public override float BodyRadius { get { return 0.2f; } }

        WeaponState Weapon { get { return weapons[current]; } }

        public void Setup(Transform head, Transform gunHand, Transform gunController, Transform wrist)
        {
            this.head = head;
            this.gunHand = gunHand;
            this.gunController = gunController;
            this.wrist = wrist;
            view = head.GetComponent<Camera>();
            if (view != null) sky = view.backgroundColor;
            SetTeam(Team.Black);
            helpUntil = Time.time + HelpSeconds;

            for (int i = 0; i < weapons.Length; i++)
            {
                WeaponKind kind = (WeaponKind)i;
                weapons[i] = new WeaponState(WeaponStats.Get(kind));
                Transform gun = Models.Build("Player " + kind, null, Vector3.zero, Models.Gun(kind));
                if (kind == WeaponKind.RPG)
                    loadedRocket = Models.Build("Loaded rocket", gun, Models.RocketInTube, Models.Rocket).gameObject;
                guns[i] = gun.gameObject;
            }

            ammoText = Models.Text("Ammo", 0.004f, Color.white);
            wristText = Models.Text("Wrist display", 0.005f, Color.white);
            message = Models.Text("Message", 0.014f, Color.white);

            trigger = Listen("trigger", InputActionType.Value, "<XRController>{RightHand}/trigger");
            aim = Listen("aim", InputActionType.Value, "<XRController>{RightHand}/pointerRotation");
            change = Listen("change gun", InputActionType.Button, "<XRController>{RightHand}/secondaryButton");
            reload = Listen("reload", InputActionType.Value, "<XRController>{LeftHand}/trigger");
            swapTeam = Listen("change team", InputActionType.Button, "<XRController>{LeftHand}/secondaryButton");

            ShowGun();
            Revive();
        }

        static InputAction Listen(string name, InputActionType type, string binding)
        {
            var action = new InputAction(name, type, binding);
            action.Enable();
            return action;
        }

        void OnDestroy()
        {
            foreach (InputAction action in new[] { trigger, aim, change, reload, swapTeam })
                if (action != null) action.Dispose();
        }

        public override void Spawn()
        {
            // HandMovement.Teleport moves the head, hands and body together.
            Vector3 point = WarGame.Instance.SpawnPoint(Team) + Vector3.up * EyeHeight;
            SendMessage("Teleport", point, SendMessageOptions.DontRequireReceiver);
            foreach (WeaponState weapon in weapons) weapon.Refill();
            Revive();
            ShowGun();
        }

        protected override void OnHurt()
        {
            redUntil = Time.time + 0.15f;
            Effects.Instance.Ouch(head.position);
            Buzz(XRNode.LeftHand, 0.6f, 0.12f);
        }

        protected override void OnDied()
        {
            Effects.Instance.Ouch(head.position);
            Buzz(XRNode.LeftHand, 1f, 0.4f);
            Buzz(XRNode.RightHand, 1f, 0.4f);
            ShowGun();
        }

        static void Buzz(XRNode hand, float strength, float seconds)
        {
            UnityEngine.XR.InputDevice device = InputDevices.GetDeviceAtXRNode(hand);
            if (device.isValid) device.SendHapticImpulse(0, strength, seconds);
        }

        void ShowGun()
        {
            for (int i = 0; i < guns.Length; i++) guns[i].SetActive(Alive && i == current);
        }

        // Runs after your hands have moved, so the gun never lags behind.
        void LateUpdate()
        {
            if (swapTeam.WasPressedThisFrame()) WarGame.Instance.SwapPlayerTeam(this);
            if (!Alive && WarGame.Instance.Playing && Time.time > DiedAt + RespawnSeconds) Spawn();

            Heal();
            HoldGun();
            if (Alive) UseGun();
            else triggerHeld = trigger.ReadValue<float>() > TriggerDown;
            ShowDisplays();
        }

        public void SetTeam(Team team)
        {
            Team = team;
            foreach (GameObject ape in WarGame.Instance.PlayerApes) ApeSkin.Wear(ape, team);
        }

        void HoldGun()
        {
            // The pointer pose is where the controller points. Without one, use the controller itself.
            Quaternion pointer = aim.ReadValue<Quaternion>();
            bool hasPointer = Mathf.Abs(Quaternion.Dot(pointer, pointer) - 1f) < 0.1f;
            Quaternion rotation = hasPointer ? transform.rotation * pointer : gunController.rotation;
            guns[current].transform.SetPositionAndRotation(gunHand.position, rotation);
        }

        void UseGun()
        {
            float now = Time.time;
            if (Weapon.Tick(now)) Effects.Instance.Click(gunHand.position);

            if (change.WasPressedThisFrame())
            {
                Weapon.CancelReload();
                current = (current + 1) % weapons.Length;
                if (Weapon.Ammo == 0) Weapon.StartReload(now);
                ShowGun();
                HoldGun();
                Effects.Instance.Click(gunHand.position);
            }
            float squeeze = reload.ReadValue<float>();
            bool wasReloading = reloadHeld;
            reloadHeld = squeeze > (wasReloading ? TriggerUp : TriggerDown);
            if (reloadHeld && !wasReloading && Weapon.StartReload(now)) Effects.Instance.Click(gunHand.position);

            float pull = trigger.ReadValue<float>();
            bool wasHeld = triggerHeld;
            triggerHeld = pull > (wasHeld ? TriggerUp : TriggerDown);
            bool pressed = triggerHeld && !wasHeld;
            loadedRocket.SetActive(weapons[(int)WeaponKind.RPG].Ammo > 0);

            if (!WarGame.Instance.Playing) return;
            if (Weapon.TryFire(now, triggerHeld, pressed))
            {
                Transform gun = guns[current].transform;
                Combat.Fire(this, Weapon.stats, gunHand.position,
                    gun.TransformPoint(Models.Muzzle(Weapon.stats.kind)), gun.forward);
                bool big = Weapon.stats.kind == WeaponKind.RPG;
                Buzz(XRNode.RightHand, big ? 1f : 0.5f, big ? 0.25f : 0.05f);
            }
            else if (pressed && Weapon.Reloading) Effects.Instance.Click(gunHand.position);
        }

        void ShowDisplays()
        {
            WarGame game = WarGame.Instance;

            ammoText.gameObject.SetActive(Alive);
            ammoText.text = Weapon.stats.name + "\n" + (Weapon.Reloading ? "RELOADING" : Weapon.Ammo + " / " + Weapon.stats.magazine);
            Place(ammoText, gunHand.position + Vector3.up * 0.2f);

            wristText.text = "HEALTH " + Mathf.CeilToInt(Health) + "\n" + game.ScoreLine;
            wristText.color = Health < 35f ? new Color(1f, 0.35f, 0.3f) : Color.white;
            Place(wristText, wrist.position + Vector3.up * 0.14f);

            string words = game.Banner;
            if (words == "" && !Alive) words = "KNOCKED OUT\nback in " + Mathf.Max(1, Mathf.CeilToInt(DiedAt + RespawnSeconds - Time.time));
            if (words == "" && Time.time < helpUntil)
                words = "MONKEY WAR\nright trigger: shoot     left trigger: reload\nB: change gun     Y: change team";
            message.text = words;
            Vector3 ahead = Vector3.ProjectOnPlane(head.forward, Vector3.up);
            if (ahead.sqrMagnitude < 0.01f) ahead = transform.forward;
            Place(message, head.position + ahead.normalized * 2f + Vector3.up * 0.2f);

            if (view != null)
                view.backgroundColor = !Alive ? new Color(0.25f, 0.08f, 0.08f)
                    : Time.time < redUntil ? new Color(0.8f, 0.25f, 0.2f) : sky;
        }

        void Place(TextMesh text, Vector3 position)
        {
            Vector3 away = position - head.position;
            if (away.sqrMagnitude < 0.0001f) return;
            text.transform.SetPositionAndRotation(position, Quaternion.LookRotation(away));
        }
    }
}
