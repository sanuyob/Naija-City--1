using UnityEngine;

namespace UrbanStrike
{
    public class VehicleInteractor : MonoBehaviour
    {
        public float enterDistance = 3.2f;
        public CarController nearbyVehicle;
        public CameraFollow cameraFollow;

        private CharacterController characterController;
        private PlayerMotor motor;
        private WeaponController weapon;
        private Renderer[] playerRenderers;
        private bool driving;
        private CarController currentVehicle;

        public bool IsDriving => driving;
        public CarController CurrentVehicle => currentVehicle;

        private void Awake()
        {
            characterController = GetComponent<CharacterController>();
            motor = GetComponent<PlayerMotor>();
            weapon = GetComponentInChildren<WeaponController>();
            playerRenderers = GetComponentsInChildren<Renderer>(true);
        }

        private void Update()
        {
            if (driving)
            {
                if (Input.GetKeyDown(KeyCode.F) || MobileControls.ConsumeInteract())
                    ExitVehicle();
                return;
            }

            if (nearbyVehicle == null || nearbyVehicle.IsDestroyed) return;
            float distance = Vector3.Distance(transform.position, nearbyVehicle.transform.position);
            if (distance <= enterDistance && (Input.GetKeyDown(KeyCode.F) || MobileControls.ConsumeInteract()))
                EnterVehicle(nearbyVehicle);
        }

        public void EnterVehicle(CarController vehicle)
        {
            if (vehicle == null || vehicle.IsDestroyed || driving) return;
            currentVehicle = vehicle;
            driving = true;
            if (motor != null) motor.enabled = false;
            if (weapon != null) weapon.enabled = false;
            if (characterController != null) characterController.enabled = false;
            foreach (Renderer r in playerRenderers) if (r != null) r.enabled = false;

            transform.SetParent(vehicle.transform, false);
            transform.localPosition = vehicle.seatAnchor != null ? vehicle.transform.InverseTransformPoint(vehicle.seatAnchor.position) : new Vector3(0f, 0.55f, -0.1f);
            transform.localRotation = Quaternion.identity;
            if (cameraFollow != null && vehicle.seatAnchor != null) cameraFollow.target = vehicle.seatAnchor;
            MobileControls.MoveInput = Vector2.zero;
            Debug.Log("Entered vehicle. WASD to drive, Space to brake, F to exit.");
        }

        public void ExitVehicle()
        {
            if (!driving || currentVehicle == null) return;
            Transform exit = currentVehicle.exitAnchor;
            Vector3 exitPosition = exit != null ? exit.position : currentVehicle.transform.position + currentVehicle.transform.right * 2.2f;
            transform.SetParent(null, true);
            transform.position = exitPosition + Vector3.up * 0.1f;
            transform.rotation = Quaternion.Euler(0f, currentVehicle.transform.eulerAngles.y, 0f);

            foreach (Renderer r in playerRenderers) if (r != null) r.enabled = true;
            if (characterController != null) characterController.enabled = true;
            if (motor != null) motor.enabled = true;
            if (weapon != null) weapon.enabled = true;
            if (cameraFollow != null) cameraFollow.target = transform;

            driving = false;
            currentVehicle = null;
            MobileControls.MoveInput = Vector2.zero;
            MobileControls.CarBrake = false;
            Debug.Log("Exited vehicle.");
        }
    }
}