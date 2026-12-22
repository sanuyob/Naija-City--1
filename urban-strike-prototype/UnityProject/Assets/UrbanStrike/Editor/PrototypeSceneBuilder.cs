using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;
using UrbanStrike;

namespace UrbanStrike.Editor
{
    public static class PrototypeSceneBuilder
    {
        private static Material asphalt, concrete, paint, glass, brick, blue, foliage, enemyMat, bossMat, playerMat, metal, yellow;

        [MenuItem("Urban Strike/Build Small City Prototype")]
        public static void Build()
        {
            EnsureFolders();
            CreateMaterials();
            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            BuildEnvironment();
            BuildLighting();
            GameObject player = BuildPlayer();
            GameObject vehicle = BuildVehicle(player.transform);
            BuildEnemies(player.transform);
            BuildCamera(player.transform);
            BuildHUD(player, vehicle);
            EditorSceneManager.MarkSceneDirty(scene);
            EditorSceneManager.SaveScene(scene, "Assets/UrbanStrike/Scenes/UrbanStrike_SmallCity.unity");
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            EditorUtility.DisplayDialog("Urban Strike", "Small city scene created. Press Play to test.", "OK");
        }

        private static void EnsureFolders()
        {
            if (!AssetDatabase.IsValidFolder("Assets/UrbanStrike")) AssetDatabase.CreateFolder("Assets", "UrbanStrike");
            if (!AssetDatabase.IsValidFolder("Assets/UrbanStrike/Scenes")) AssetDatabase.CreateFolder("Assets/UrbanStrike", "Scenes");
            if (!AssetDatabase.IsValidFolder("Assets/UrbanStrike/Materials")) AssetDatabase.CreateFolder("Assets/UrbanStrike", "Materials");
        }

        private static Material Mat(string name, Color color)
        {
            string path = "Assets/UrbanStrike/Materials/" + name.Replace(" ", "_") + ".mat";
            Material m = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (m == null)
            {
                Shader shader = Shader.Find("Standard");
                if (shader == null) shader = Shader.Find("Universal Render Pipeline/Lit");
                m = new Material(shader);
                AssetDatabase.CreateAsset(m, path);
            }
            m.color = color;
            EditorUtility.SetDirty(m);
            return m;
        }

        private static void CreateMaterials()
        {
            asphalt = Mat("Asphalt", new Color(.085f,.10f,.12f));
            concrete = Mat("Concrete", new Color(.39f,.42f,.44f));
            paint = Mat("Lane Paint", new Color(.9f,.83f,.62f));
            glass = Mat("Blue Glass", new Color(.10f,.25f,.34f));
            brick = Mat("Warm Brick", new Color(.42f,.22f,.17f));
            blue = Mat("Office Blue", new Color(.20f,.31f,.39f));
            foliage = Mat("Tree Green", new Color(.10f,.29f,.14f));
            enemyMat = Mat("Raider Orange", new Color(.85f,.20f,.045f));
            bossMat = Mat("Boss Crimson", new Color(.35f,.015f,.025f));
            playerMat = Mat("Player Teal", new Color(.025f,.52f,.55f));
            metal = Mat("Street Metal", new Color(.15f,.17f,.19f));
            yellow = Mat("Warning Yellow", new Color(.95f,.63f,.08f));
        }

        private static void BuildEnvironment()
        {
            Cube("City Ground", new Vector3(0,-.65f,0), new Vector3(110,1,110), concrete);
            Cube("Main Street", new Vector3(0,-.04f,0), new Vector3(13,.12f,104), asphalt);
            Cube("Cross Street", new Vector3(0,-.035f,17), new Vector3(104,.13f,11), asphalt);
            Cube("West Walkway", new Vector3(-8.2f,.02f,0), new Vector3(3.2f,.25f,104), concrete);
            Cube("East Walkway", new Vector3(8.2f,.02f,0), new Vector3(3.2f,.25f,104), concrete);
            Cube("North Walkway", new Vector3(0,.02f,23.6f), new Vector3(104,.25f,2.8f), concrete);
            Cube("South Walkway", new Vector3(0,.02f,10.4f), new Vector3(104,.25f,2.8f), concrete);

            for (int z=-48; z<=48; z+=8)
            {
                Cube("Center Dash", new Vector3(0,.03f,z), new Vector3(.16f,.025f,3.5f), paint);
                Cube("Road Edge Left", new Vector3(-6.1f,.03f,z), new Vector3(.10f,.025f,3.5f), paint);
                Cube("Road Edge Right", new Vector3(6.1f,.03f,z), new Vector3(.10f,.025f,3.5f), paint);
            }

            Building("Northwest Apartments", new Vector3(-25,0,35), new Vector3(20,18,22), brick);
            Building("Northeast Offices", new Vector3(25,0,35), new Vector3(20,25,22), blue);
            Building("West Warehouse", new Vector3(-29,0,0), new Vector3(20,14,28), glass);
            Building("East Depot", new Vector3(29,0,0), new Vector3(20,12,28), brick);
            Building("Southwest Offices", new Vector3(-25,0,-35), new Vector3(20,21,20), blue);
            Building("Southeast Block", new Vector3(25,0,-35), new Vector3(20,15,20), glass);

            for (int z=-40; z<=40; z+=20)
            {
                Lamp(new Vector3(-9.5f,0,z)); Lamp(new Vector3(9.5f,0,z));
                Tree(new Vector3(-12.3f,0,z+5)); Tree(new Vector3(12.3f,0,z-5));
            }
            Cube("Road Barrier", new Vector3(-4.4f,.6f,30), new Vector3(3.2f,1.2f,.7f), yellow);
            Cube("Cover Block A", new Vector3(-3.8f,.75f,-10), new Vector3(2.3f,1.5f,1.2f), metal);
            Cube("Cover Block B", new Vector3(3.8f,.75f,-24), new Vector3(2.3f,1.5f,1.2f), metal);
            Cube("Supply Crate", new Vector3(4.5f,.65f,-36), new Vector3(1.3f,1.3f,1.3f), brick);
            Cube("Supply Crate Top", new Vector3(4.5f,1.95f,-36), new Vector3(1.1f,1.1f,1.1f), brick);
        }

        private static void Building(string name, Vector3 p, Vector3 s, Material m)
        {
            Cube(name, p+Vector3.up*s.y*.5f, s, m);
            for (float y=2.5f; y<s.y-1f; y+=3.2f)
                Cube(name+" Window Strip", p+new Vector3(0,y,-s.z*.501f), new Vector3(s.x*.78f,1.1f,.08f), glass);
            Cube(name+" Sign", p+new Vector3(0,1.7f,-s.z*.51f), new Vector3(s.x*.45f,.5f,.15f), yellow);
        }

        private static void Lamp(Vector3 p)
        {
            Cylinder("Street Lamp Pole", p+Vector3.up*3f,.09f,6f,metal);
            Cube("Street Lamp Arm", p+new Vector3(.65f,5.7f,0), new Vector3(1.4f,.1f,.1f),metal);
            Sphere("Lamp Bulb", p+new Vector3(1.2f,5.55f,0), Vector3.one*.22f, yellow);
        }

        private static void Tree(Vector3 p)
        {
            Cylinder("Tree Trunk",p+Vector3.up*1.3f,.25f,2.6f,brick);
            Sphere("Tree Crown",p+Vector3.up*3.1f,new Vector3(2.4f,2.7f,2.4f),foliage);
        }

        private static GameObject BuildPlayer()
        {
            GameObject p = GameObject.CreatePrimitive(PrimitiveType.Capsule);
            p.name="Player"; p.tag="Player"; p.transform.position=new Vector3(0,1.1f,12);
            p.GetComponent<Renderer>().sharedMaterial=playerMat;
            Object.DestroyImmediate(p.GetComponent<CapsuleCollider>());
            CharacterController cc=p.AddComponent<CharacterController>(); cc.height=2; cc.radius=.45f; cc.center=Vector3.up;
            p.AddComponent<PlayerMotor>();
            Health h=p.AddComponent<Health>(); h.maxHealth=100;
            GameObject rifle=new GameObject("Rifle"); rifle.transform.SetParent(p.transform,false);
            rifle.AddComponent<WeaponController>();
            p.AddComponent<VehicleInteractor>();
            return p;
        }

        private static GameObject BuildVehicle(Transform player)
        {
            GameObject car = new GameObject("Naija Street Coupe");
            car.transform.position = new Vector3(3.1f, 0.72f, 12.5f);
            car.transform.rotation = Quaternion.identity;

            Rigidbody rb = car.AddComponent<Rigidbody>();
            rb.mass = 1250f;
            rb.centerOfMass = new Vector3(0f, -0.48f, 0f);
            BoxCollider chassis = car.AddComponent<BoxCollider>();
            chassis.center = new Vector3(0f, 0.35f, 0f);
            chassis.size = new Vector3(1.95f, 0.62f, 4.05f);

            Material carPaint = Mat("Coupe Teal Paint", new Color(0.025f, 0.32f, 0.34f));
            Material trim = Mat("Coupe Dark Trim", new Color(0.07f, 0.085f, 0.095f));
            Material wheelMat = Mat("Coupe Tyre Rubber", new Color(0.025f, 0.028f, 0.03f));
            Material window = Mat("Coupe Glass", new Color(0.07f, 0.16f, 0.19f));
            Material lightMat = Mat("Coupe Lamps", new Color(0.95f, 0.78f, 0.48f));

            Renderer body = VehiclePart(car.transform, "Lower Body", new Vector3(0f, 0.36f, 0f), new Vector3(1.95f, 0.55f, 4.05f), carPaint);
            VehiclePart(car.transform, "Hood", new Vector3(0f, 0.69f, 1.12f), new Vector3(1.82f, 0.18f, 1.25f), carPaint);
            VehiclePart(car.transform, "Roof", new Vector3(0f, 1.02f, -0.22f), new Vector3(1.58f, 0.18f, 1.72f), carPaint);
            VehiclePart(car.transform, "Cabin", new Vector3(0f, 0.98f, -0.15f), new Vector3(1.58f, 0.56f, 1.88f), window);
            VehiclePart(car.transform, "Front Bumper", new Vector3(0f, 0.18f, 2.08f), new Vector3(1.92f, 0.22f, 0.16f), trim);
            VehiclePart(car.transform, "Rear Bumper", new Vector3(0f, 0.18f, -2.08f), new Vector3(1.92f, 0.22f, 0.16f), trim);
            VehiclePart(car.transform, "Front Left Lamp", new Vector3(-0.65f, 0.48f, 2.05f), new Vector3(0.42f, 0.15f, 0.06f), lightMat);
            VehiclePart(car.transform, "Front Right Lamp", new Vector3(0.65f, 0.48f, 2.05f), new Vector3(0.42f, 0.15f, 0.06f), lightMat);
            VehiclePart(car.transform, "Rear Left Lamp", new Vector3(-0.65f, 0.45f, -2.05f), new Vector3(0.35f, 0.17f, 0.06f), bossMat);
            VehiclePart(car.transform, "Rear Right Lamp", new Vector3(0.65f, 0.45f, -2.05f), new Vector3(0.35f, 0.17f, 0.06f), bossMat);

            Transform seat = new GameObject("Driver Seat").transform;
            seat.SetParent(car.transform, false);
            seat.localPosition = new Vector3(-0.38f, 0.58f, -0.28f);
            Transform exit = new GameObject("Driver Exit Point").transform;
            exit.SetParent(car.transform, false);
            exit.localPosition = new Vector3(-1.8f, -0.45f, 0f);

            CarController controller = car.AddComponent<CarController>();
            VehicleDamage damage = car.AddComponent<VehicleDamage>();
            damage.bodyRenderers = new Renderer[] { body, car.transform.Find("Hood").GetComponent<Renderer>(), car.transform.Find("Roof").GetComponent<Renderer>() };

            CarController.WheelUnit[] wheelUnits = new CarController.WheelUnit[4];
            Vector3[] wheelPositions =
            {
                new Vector3(-0.96f, -0.22f, 1.28f),
                new Vector3(0.96f, -0.22f, 1.28f),
                new Vector3(-0.96f, -0.22f, -1.28f),
                new Vector3(0.96f, -0.22f, -1.28f)
            };

            for (int i = 0; i < wheelPositions.Length; i++)
            {
                GameObject wheelBase = new GameObject("Wheel Collider " + i);
                wheelBase.transform.SetParent(car.transform, false);
                wheelBase.transform.localPosition = wheelPositions[i];
                WheelCollider wc = wheelBase.AddComponent<WheelCollider>();
                wc.mass = 35f;
                wc.radius = 0.38f;
                wc.suspensionDistance = 0.2f;
                wc.wheelDampingRate = 1.4f;
                wc.forceAppPointDistance = 0.18f;
                JointSpring spring = wc.suspensionSpring;
                spring.spring = 32000f;
                spring.damper = 4200f;
                spring.targetPosition = 0.52f;
                wc.suspensionSpring = spring;
                WheelFrictionCurve forward = wc.forwardFriction;
                forward.extremumSlip = 0.38f; forward.extremumValue = 1f;
                forward.asymptoteSlip = 0.8f; forward.asymptoteValue = 0.75f; forward.stiffness = 1.35f;
                wc.forwardFriction = forward;
                WheelFrictionCurve sideways = wc.sidewaysFriction;
                sideways.extremumSlip = 0.22f; sideways.extremumValue = 1f;
                sideways.asymptoteSlip = 0.5f; sideways.asymptoteValue = 0.78f; sideways.stiffness = 1.5f;
                wc.sidewaysFriction = sideways;

                GameObject visualRoot = new GameObject("Wheel Visual " + i);
                visualRoot.transform.SetParent(car.transform, false);
                visualRoot.transform.localPosition = wheelPositions[i];
                GameObject tyre = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
                tyre.name = "Tyre";
                tyre.transform.SetParent(visualRoot.transform, false);
                tyre.transform.localRotation = Quaternion.Euler(0f, 0f, 90f);
                tyre.transform.localScale = new Vector3(0.78f, 0.2f, 0.78f);
                tyre.GetComponent<Renderer>().sharedMaterial = wheelMat;
                Object.DestroyImmediate(tyre.GetComponent<Collider>());

                wheelUnits[i] = new CarController.WheelUnit
                {
                    collider = wc,
                    visual = visualRoot.transform,
                    steering = i < 2,
                    driven = i >= 2
                };
            }

            controller.wheels = wheelUnits;
            controller.seatAnchor = seat;
            controller.exitAnchor = exit;
            controller.interactor = player.GetComponent<VehicleInteractor>();
            player.GetComponent<VehicleInteractor>().nearbyVehicle = controller;
            return car;
        }

        private static Renderer VehiclePart(Transform parent, string name, Vector3 position, Vector3 scale, Material material)
        {
            GameObject part = GameObject.CreatePrimitive(PrimitiveType.Cube);
            part.name = name;
            part.transform.SetParent(parent, false);
            part.transform.localPosition = position;
            part.transform.localScale = scale;
            Renderer renderer = part.GetComponent<Renderer>();
            renderer.sharedMaterial = material;
            Collider collider = part.GetComponent<Collider>();
            if (collider != null) Object.DestroyImmediate(collider);
            return renderer;
        }

        private static void BuildEnemies(Transform target)
        {
            SpawnEnemy("Raider Alpha",new Vector3(-4,1.05f,-8),target,false);
            SpawnEnemy("Raider Bravo",new Vector3(4,1.05f,-21),target,false);
            SpawnEnemy("Raider Charlie",new Vector3(-4.5f,1.05f,-32),target,false);
            SpawnEnemy("BOSS - WARLORD",new Vector3(0,1.35f,-43),target,true);
        }

        private static void SpawnEnemy(string name,Vector3 pos,Transform target,bool boss)
        {
            GameObject e=GameObject.CreatePrimitive(PrimitiveType.Capsule);
            e.name=name; e.transform.position=pos;
            e.transform.localScale=boss?new Vector3(1.65f,1.45f,1.65f):Vector3.one;
            e.GetComponent<Renderer>().sharedMaterial=boss?bossMat:enemyMat;
            Object.DestroyImmediate(e.GetComponent<CapsuleCollider>());
            CharacterController cc=e.AddComponent<CharacterController>();
            cc.height=boss?2.7f:2f; cc.radius=boss?.72f:.46f; cc.center=Vector3.up*(boss?1.35f:1f);
            Health h=e.AddComponent<Health>(); h.maxHealth=boss?400:85;
            EnemyAI ai=e.AddComponent<EnemyAI>(); ai.target=target; ai.isBoss=boss;
            ai.moveSpeed=boss?2.1f:3f; ai.attackRange=boss?25f:18f;
            ai.attackCooldown=boss?1.25f:1.8f; ai.attackDamage=boss?14:7;
        }

        private static void BuildCamera(Transform target)
        {
            GameObject c=new GameObject("Main Camera",typeof(Camera),typeof(AudioListener));
            c.tag="MainCamera"; c.GetComponent<Camera>().fieldOfView=68;
            CameraFollow follow=c.AddComponent<CameraFollow>(); follow.target=target;
            target.GetComponent<PlayerMotor>().cameraFollow=follow;
            target.GetComponentInChildren<WeaponController>().aimCamera=c.GetComponent<Camera>();
            target.GetComponent<VehicleInteractor>().cameraFollow=follow;
        }

        private static void BuildHUD(GameObject player, GameObject vehicle)
        {
            GameObject hud=new GameObject("Mobile HUD");
            MobileHUD ui=hud.AddComponent<MobileHUD>();
            ui.playerHealth=player.GetComponent<Health>();
            ui.weapon=player.GetComponentInChildren<WeaponController>();
            ui.vehicleInteractor=player.GetComponent<VehicleInteractor>();
            ui.vehicleDamage=vehicle.GetComponent<VehicleDamage>();
        }

        private static void Cube(string n,Vector3 p,Vector3 s,Material m)
        {
            GameObject o=GameObject.CreatePrimitive(PrimitiveType.Cube);
            o.name=n; o.transform.position=p; o.transform.localScale=s; o.GetComponent<Renderer>().sharedMaterial=m;
        }
        private static void Cylinder(string n,Vector3 p,float r,float h,Material m)
        {
            GameObject o=GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            o.name=n; o.transform.position=p; o.transform.localScale=new Vector3(r*2,h*.5f,r*2); o.GetComponent<Renderer>().sharedMaterial=m;
        }
        private static void Sphere(string n,Vector3 p,Vector3 s,Material m)
        {
            GameObject o=GameObject.CreatePrimitive(PrimitiveType.Sphere);
            o.name=n; o.transform.position=p; o.transform.localScale=s; o.GetComponent<Renderer>().sharedMaterial=m;
            Object.DestroyImmediate(o.GetComponent<SphereCollider>());
        }
        private static void BuildLighting()
        {
            GameObject o=new GameObject("Sun",typeof(Light));
            Light l=o.GetComponent<Light>(); l.type=LightType.Directional; l.intensity=1.15f;
            o.transform.rotation=Quaternion.Euler(48,-32,0);
            RenderSettings.ambientLight=new Color(.48f,.5f,.55f);
        }
    }
}