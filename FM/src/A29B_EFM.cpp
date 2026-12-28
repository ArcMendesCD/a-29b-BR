// =============================================================================
// A-29B Super Tucano (EMB-314 / PT6A-68C) — Standalone 6-DOF External Flight Model
// =============================================================================
// Built against official DCS World 2.9.x EFM API (wHumanCustomPhysicsAPI.h).
// Designed to decouple flight physics from bin/avSimplest.dll (which remains
// loaded for HUD, CMFD, FLIR, ILS, and weapon systems).
//
// Key fixes over legacy ExternalSFM:
//   1. Rudder yaw-spin fix: realistic directional stability (Cn_beta = 0.14),
//      strong yaw damping (Cn_r = -0.28), natural dihedral yaw-roll coupling
//      (Cl_beta = -0.095), and bounded tail slipstream.
//   2. Vertical climb / stall freeze fix: 100% body-axis vector aerodynamics
//      (zero Euler gimbal lock at +-90 deg pitch), zero V->0 freeze/clamping,
//      full 360-deg post-stall flat-plate aerodynamics with natural pitch-down
//      recovery moment, and realistic PT6A-68C power-based thrust (~11.8 kN
//      static max — never hovers like a drone).
// =============================================================================

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <algorithm>

#define EXPORT_ED_FM_PHYSICS_IMP extern "C" __declspec(dllexport)
#include "FM/wHumanCustomPhysicsAPI_ImplementationDeclare.h"
#include "Cockpit/ccParametersAPI.h"

namespace {

constexpr double PI        = 3.14159265358979323846;
constexpr double DEG2RAD   = PI / 180.0;
constexpr double RAD2DEG   = 180.0 / PI;
constexpr double MPS2KT    = 1.9438444924406;
constexpr double RHO_SL    = 1.225;

// Embraer A-29B Super Tucano reference geometry (matching A-29B.lua)
constexpr double WING_AREA      = 19.4;    // m^2
constexpr double WING_SPAN      = 11.135;  // m
constexpr double WING_CHORD     = 1.82;    // m (MAC)
constexpr double ASPECT_RATIO   = (WING_SPAN * WING_SPAN) / WING_AREA; // 6.391
constexpr double PROP_DIAMETER  = 2.388;   // m (Hartzell 5-blade, 94 in)
// Propeller hub measured on Shapes/a-29b.EDM (arg 407 node), relative to the 3D model origin
constexpr double PROP_HUB_X     = 3.10;
constexpr double PROP_HUB_Y     = -0.526;
constexpr double PROP_DISK_AREA = PI * (PROP_DIAMETER * 0.5) * (PROP_DIAMETER * 0.5); // 4.479 m^2
constexpr double MAX_SHAFT_PWR  = 1193120.0; // W (1,600 shp PT6A-68C)
// Stall and high-alpha drag calibration (see compute_aerodynamics)
constexpr double STALL_A0       = 11.6;    // deg, separation starts to reduce lift (clean)
constexpr double STALL_W        = 7.0;     // deg, width of the stall transition
constexpr double STALL_FLAPS    = 2.0;     // deg, earlier separation with full flaps
constexpr double STALL_GEAR     = 0.7;     // deg, earlier with the gear down
constexpr double STALL_BRAKE    = 1.0;     // deg, later with the airbrake open
constexpr double CL_FLAPS       = 0.38;    // lift added by full flaps
constexpr double CD_SEP         = 5.0;     // per rad^2 above 10 deg
constexpr double ROCK           = 0.050;   // wing rock rolling moment coefficient
// Drag. CD_INDEX is the drag of one point of drag index: the stores are added in weapon_system_drag.lua,
// and the two guns, always on the aircraft, are added here.
constexpr double CD_ZERO        = 0.0266;  // no guns, no underwing pylons
constexpr double CD_INDEX       = 1.03e-4;
constexpr double DI_GUNS        = 15.0;
constexpr double OSWALD         = 0.805;
constexpr double CD_BRAKE       = 0.0235;  // airbrake open
// Engine and propeller
constexpr double PROP_ETA       = 0.871;
constexpr double PWR_SPEED_REF  = 1.0644;  // total / static pressure at Mach 0.30, reference of the power table
constexpr double IDLE_POWER     = 160000.0; // W of thrust left at flight idle (blades governed at 100 % NP)
constexpr double TQ_BLEED_POINT = 0.01;    // cockpit parameter ENG_BLEED_LOSS is in points of torque
// Propeller drag areas (D/q, m^2). Broken is an estimate.
constexpr double DQ_PROP_IDLE   = 0.09;    // flight idle
constexpr double DQ_PROP_GROUND = 0.50;    // ground idle, blades flat
constexpr double DQ_PROP_FEATH  = 0.0;     // stopped and feathered: already in CD_ZERO
constexpr double PROP_REV_TIME  = 3.0;     // s, blades from normal pitch to reverse or back (reported by a pilot)
constexpr double DQ_PROP_BROKEN = 0.60;    // bent or broken blades, stopped
// Knife-edge calibration: side force of the fuselage and fin, and rudder power
constexpr double CY_BETA        = 0.95;    // per rad
constexpr double CY_BETA2       = 0.80;    // cross-flow, per rad^2
constexpr double CY_DR          = 0.18;    // per rad of rudder
constexpr double CN_DR          = 0.085;   // per rad of rudder
constexpr double RUD_Q_LIMIT    = 0.20;    // rudder throw lost at high speed
constexpr double VNE_KT         = 320.0;   // warning and buffet start, KCAS
constexpr double VNE_BREAK_KT   = 385.0;   // the wing fails above this, KCAS
constexpr double VFE_KT         = 180.0;   // speed limit with flaps down, KCAS
constexpr double VLO_KT         = 150.0;   // speed limit with gear down, KCAS
constexpr double MAX_INT_FUEL   = 495.0;   // kg (usable internal fuel in A-29B.lua)

// Physical control surface deflection limits (radians) — A-29B Super Tucano
constexpr double MAX_ELEV_RAD   = 20.0 * DEG2RAD; // +-20 deg elevator
constexpr double MAX_AIL_RAD    = 20.0 * DEG2RAD; // +-20 deg aileron
constexpr double MAX_RUD_RAD    = 25.0 * DEG2RAD; // +-25 deg rudder

template <size_t N>
struct MovingAvg {
    double buf[N] = {0};
    size_t idx = 0;
    double sum = 0.0;
    void reset() {
        for (size_t i = 0; i < N; ++i) buf[i] = 0.0;
        idx = 0;
        sum = 0.0;
    }
    double add(double v) {
        sum -= buf[idx];
        buf[idx] = v;
        sum += v;
        idx = (idx + 1) % N;
        return sum / static_cast<double>(N);
    }
};

// DCS iCommand IDs (verified against Input/A-29B and command_defs.lua)
enum DCSCommand {
    CMD_AUT_INC_REGIME     = 66,
    CMD_AUT_DEC_REGIME     = 67,
    CMD_GEAR_TOGGLE        = 68,
    CMD_FLAPS_TOGGLE       = 72,
    CMD_AIRBRAKE_TOGGLE    = 73,
    CMD_WHEEL_BRAKE_ON     = 74,
    CMD_WHEEL_BRAKE_OFF    = 75,
    CMD_TRIM_LEFT          = 93,
    CMD_TRIM_RIGHT         = 94,
    CMD_TRIM_UP            = 95,
    CMD_TRIM_DOWN          = 96,
    CMD_TRIM_RUDDER_LEFT   = 98,
    CMD_TRIM_RUDDER_RIGHT  = 99,
    CMD_FLAPS_ON           = 145,
    CMD_FLAPS_OFF          = 146,
    CMD_AIRBRAKE_ON        = 147,
    CMD_AIRBRAKE_OFF       = 148,
    CMD_PITCH_DOWN_START   = 193, // iCommandPlaneUpStart ("Aircraft Pitch Down" in Input)
    CMD_PITCH_DOWN_STOP    = 194,
    CMD_PITCH_UP_START     = 195, // iCommandPlaneDownStart ("Aircraft Pitch Up" in Input)
    CMD_PITCH_UP_STOP      = 196,
    CMD_ROLL_LEFT_START    = 197,
    CMD_ROLL_LEFT_STOP     = 198,
    CMD_ROLL_RIGHT_START   = 199,
    CMD_ROLL_RIGHT_STOP    = 200,
    CMD_RUDDER_LEFT_START  = 201,
    CMD_RUDDER_LEFT_STOP   = 202,
    CMD_RUDDER_RIGHT_START = 203,
    CMD_RUDDER_RIGHT_STOP  = 204,
    CMD_TRIM_STOP          = 215,
    CMD_ENGINES_START      = 309,
    CMD_ENGINES_STOP       = 310,
    CMD_LEFT_ENG_START     = 311,
    CMD_LEFT_ENG_STOP      = 313,
    CMD_AP_ATT_HOLD        = 386,
    CMD_AP_ALT_HOLD        = 389,
    CMD_AP_CANCEL          = 408,
    CMD_AP_OVRD_ON         = 427,
    CMD_AP_OVRD_OFF        = 428,
    CMD_GEAR_UP            = 430,
    CMD_GEAR_DOWN          = 431,
    CMD_PARKING_BRAKE      = 855,
    CMD_THROTTLE_INC       = 1032,
    CMD_THROTTLE_DEC       = 1033,
    CMD_THROTTLE_STOP      = 1034,
    CMD_AXIS_PITCH         = 2001,
    CMD_AXIS_ROLL          = 2002,
    CMD_AXIS_RUDDER        = 2003,
    CMD_AXIS_THROTTLE      = 2004,
    CMD_AXIS_BRAKE_BOTH    = 2101,
    CMD_AXIS_BRAKE_LEFT    = 2112,
    CMD_AXIS_BRAKE_RIGHT   = 2113,
    CMD_AXIS_AIRBRAKE_A29  = 10025,
    CMD_PROP_REVERSE       = 10026,
    CMD_AXIS_THROTTLE_RATE = 10043 // Keys.ThrottleRate
};

inline double clamp(double v, double lo, double hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

inline double smoothstep(double edge0, double edge1, double x) {
    double t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

inline double move_toward(double cur, double target, double max_delta) {
    if (cur < target) return std::min(cur + max_delta, target);
    if (cur > target) return std::max(cur - max_delta, target);
    return target;
}

struct Vec3 {
    double x = 0.0;
    double y = 0.0;
    double z = 0.0;
};

// -----------------------------------------------------------------------------
// Combat damage: integrity per damage cell, 1.0 = intact, 0.0 = destroyed / torn off.
// Array index 0 = left side, 1 = right side.
// -----------------------------------------------------------------------------
// Wing G limits. Above G_LIMIT_* the alarm sounds and the airframe shakes. Above G_BREAK_* for
// G_BREAK_TIME seconds the more loaded wing tears off at the root. Heavy: more than 300 kg of stores.
constexpr double G_LIMIT_POS       = 7.0,  G_LIMIT_NEG       = -3.5;
constexpr double G_LIMIT_POS_HEAVY = 5.5,  G_LIMIT_NEG_HEAVY = -2.5;
constexpr double G_BREAK_POS       = 9.45, G_BREAK_NEG       = -4.73;
constexpr double G_BREAK_POS_HEAVY = 7.43, G_BREAK_NEG_HEAVY = -3.38;
constexpr double G_BREAK_TIME      = 0.35; // s

struct CombatDamage {
    double wing_in[2]   = {1.0, 1.0}; // WING_x_IN      (35 / 36)
    double wing_mid[2]  = {1.0, 1.0}; // WING_x_CENTER  (29 / 30)
    double wing_out[2]  = {1.0, 1.0}; // WING_x_OUT     (23 / 24)
    double aileron[2]   = {1.0, 1.0}; // AILERON_x      (25 / 26)
    double flap[2]      = {1.0, 1.0}; // FLAP_x         (37 / 38)
    double stab[2]      = {1.0, 1.0}; // STABILIZATOR_x (47 / 48)
    double elevator[2]  = {1.0, 1.0}; // ELEVATOR_x     (51 / 52)
    double fin          = 1.0;        // FIN            (39 / 40 / 43)
    double rudder       = 1.0;        // RUDDER         (53 / 54)
    double tail         = 1.0;        // TAIL           (55, sides 56 / 57)
    double tank[2]      = {1.0, 1.0}; // FUEL_TANK_x    (61 / 62)
    double fuel_lost[2] = {0.0, 0.0}; // kg already drained through each side

    static bool   gone(double v) { return v < 0.05; }
    // Holed but attached skin keeps most of its lift; a torn-off part keeps none.
    static double area(double v) { return gone(v) ? 0.0 : 0.75 + 0.25 * v; }

    // Remaining lift of one half wing: total share and spanwise moment arm (m).
    void half_wing(int i, double& lift, double& moment) const {
        const double a = area(wing_in[i]);
        const double b = (a > 0.0) ? area(wing_mid[i]) : 0.0;
        const double c = (b > 0.0) ? area(wing_out[i]) : 0.0;
        lift   = 0.60 * a + 0.27 * b + 0.13 * c;
        moment = 0.60 * 1.30 * a + 0.27 * 3.85 * b + 0.13 * 5.00 * c;
    }
    double aileron_auth() const {
        double k = 0.0;
        for (int i = 0; i < 2; ++i)
            if (!gone(wing_in[i]) && !gone(wing_mid[i]) && !gone(wing_out[i])) k += 0.5 * aileron[i];
        return k;
    }
    double tailplane() const { return gone(tail) ? 0.0 : 0.5 * (area(stab[0]) + area(stab[1])); }
    double elevator_auth() const {
        if (gone(tail)) return 0.0;
        double k = 0.0;
        for (int i = 0; i < 2; ++i) if (!gone(stab[i])) k += 0.5 * elevator[i];
        return k;
    }
    double fin_area()    const { return gone(tail) ? 0.0 : area(fin); }
    double rudder_auth() const { return (gone(tail) || gone(fin)) ? 0.0 : rudder; }
    double worst() const {
        double m = std::min(std::min(fin, rudder), tail);
        for (int i = 0; i < 2; ++i)
            for (double v : {wing_in[i], wing_mid[i], wing_out[i], aileron[i], flap[i], stab[i], elevator[i], tank[i]})
                m = std::min(m, v);
        return m;
    }
};

struct A29BState {
    // Outputs to DCS
    Vec3 force_body;
    Vec3 moment_body;
    Vec3 cg = {-0.4697, -0.552, 0.0};

    // Mass & Fuel
    double mass             = 3900.0;
    double internal_fuel    = 336.0;
    double external_fuel[8] = {0};
    double fuel_burned_step = 0.0;
    bool   unlimited_fuel   = false;
    bool   immortal         = false;
    bool   easy_flight      = false;

    // Atmosphere & Surface
    double altitude_asl     = 0.0;
    double surface_h        = 0.0;
    double h_agl            = 100.0;
    double terrain_h        = 0.0;   // ground only (surface_h also counts buildings and trees)
    bool   terrain_valid    = false;
    Vec3   terrain_n        = {0.0, 1.0, 0.0};
    double terrain_slope    = 0.0;   // ground rise per metre ahead of the aircraft
    double temperature_k    = 288.15;
    double speed_of_sound   = 340.29;
    double rho              = RHO_SL;
    double pressure_pa      = 101325.0;

    // Kinematics (body axes: X fwd, Y up, Z right)
    Vec3 vel_body;
    Vec3 wind_body;
    Vec3 omega_body;   // wx=roll(RWD+), wy=yaw(NL+), wz=pitch(NU+)
    Vec3 acc_body;
    Vec3 vel_world;
    Vec3 pos_world;
    double pitch_rad        = 0.0;
    double roll_rad         = 0.0;
    double yaw_rad          = 0.0;
    double alpha_rad        = 0.0;
    double beta_rad         = 0.0;
    double prev_alpha_rad   = 0.0;
    double prev_beta_rad    = 0.0;
    double alpha_dot        = 0.0;
    double beta_dot         = 0.0;
    MovingAvg<10> alpha_dot_avg;
    MovingAvg<10> beta_dot_avg;
    double tas_mps          = 0.0;
    double ias_mps          = 0.0;
    double mach             = 0.0;

    // Pilot Controls (raw axes & digital keys)
    double axis_pitch       = 0.0; // +1 pull (nose up)
    double axis_roll        = 0.0; // +1 right wing down
    double axis_rudder      = 0.0; // +1 right pedal (nose right)
    double throttle_cmd     = 0.0; // 0..1

    // Two players: the one who does not fly follows the controls of the other (crew_controls.lua)
    bool   crew_follow      = false;
    double crew_throttle    = 0.0, crew_pitch = 0.0, crew_roll = 0.0, crew_yaw = 0.0;
    double throttle_axis    = 0.0;   // where the own lever is, 0..1
    double throttle_pickup  = -1.0;  // after taking the control: the power stays until the own lever moves from here

    int    key_pitch        = 0;   // -1 down, +1 up
    int    key_roll         = 0;   // -1 left, +1 right
    int    key_rudder       = 0;   // -1 left, +1 right
    int    key_throttle     = 0;   // -1 dec, +1 inc
    double throttle_rate    = 0.0; // -1..+1, self-centering stick: moves the throttle while it is held
    int    key_trim_pitch   = 0;
    int    key_trim_roll    = 0;
    int    key_trim_rudder  = 0;

    // Filtered actuator positions
    double pitch_input      = 0.0;
    double roll_input       = 0.0;
    double rudder_input     = 0.0;
    double trim_pitch       = 0.0;
    double trim_roll        = 0.0;
    double trim_rudder      = 0.0;

    // Secondary surfaces & gear
    double gear_target      = 1.0; // 1 = down, 0 = up
    double gear_pos         = 1.0;
    double flaps_target     = 0.0; // 0 = up, 1 = down
    double flaps_pos        = 0.0;
    double airbrake_target  = 0.0;
    double airbrake_pos     = 0.0;

    // Brakes & Suspension feedback
    double brake_both       = 0.0;
    double brake_left_axis  = 0.0;
    double brake_right_axis = 0.0;
    bool   brake_key        = false;
    bool   parking_brake    = false;
    double brake_left_eff   = 0.0;
    double brake_right_eff  = 0.0;
    double nws_angle_rad    = 0.0;
    bool   wow_nose         = false;
    bool   wow_left         = false;
    bool   wow_right        = false;

    // Engine (PT6A-68C)
    bool   engine_running   = true;
    bool   engine_starting  = false;
    double ng_rel           = 0.646; // 0..1.02 (0.646 = idle, 0.84 = 10% TQ, 1.0 = 100% TQ)
    double np_rpm           = 1200.0; // 0..2000 RPM
    double prop_phase       = 0.0;   // 0..1 draw arg 407
    double prop_feather     = 0.0;   // 0 = governed pitch, 1 = feathered (blade angle and drag)
    double thrust_n         = 0.0;
    double torque_rel       = 0.0;   // 0..1.05, asked by the throttle
    double pwr_factor       = 1.0;   // 0..1, power available at this altitude, temperature and speed
    double torque_out       = 0.0;   // torque_rel * pwr_factor: torque at the propeller, shown by the EICAS
    double bleed_loss       = 0.0;   // points of torque lost (inertial separator) or gained (air conditioning off)
    double ground_idle      = 1.0;   // 1 on the wheels, 0 in flight
    double fuel_flow_kgps   = 0.0;
    double itt_c            = 460.0; // T5 before turbine (C)
    double slipstream_mps   = 0.0;

    // Autopilot (attitude, altitude, HDG, NAV waypoint, and ILS APR/GS)
    bool   ap_att_hold       = false;
    bool   ap_alt_hold       = false;
    bool   ap_hdg_hold       = false;
    bool   ap_lat_active     = false;
    bool   ap_gs_active      = false;
    bool   ap_override       = false;
    double ap_target_pitch   = 0.0;
    double ap_target_roll    = 0.0;
    double ap_target_alt     = 0.0;
    double ap_hdg_err_deg    = 0.0; // signed shortest-turn error (+ = right, - = left)
    double ap_lat_bank_deg   = 0.0; // unified target bank for HDG / NAV / APR
    double ap_gs_pitch_deg   = 0.0; // target pitch for ILS GS
    double ap_pitch_cmd_filt = 0.0; // rate-limited smooth AP pitch command
    double ap_roll_cmd_filt  = 0.0; // rate-limited smooth AP roll command

    // Ground reverse/beta, engine thermal limits, combat damage & structural limits
    bool   prop_reverse      = false; // selected by the pilot
    double prop_rev_pos      = 0.0;   // blades: 0 = normal pitch, 0.5 = flat (no thrust), 1 = full reverse
    double eng_overheat_tmr  = 0.0;
    double eng_health        = 1.0; // 1.0 healthy -> 0.0 destroyed
    bool   eng_limit_warn    = false;
    double prop_health       = 1.0;   // 1.0 healthy -> 0.0 blades broken (ground strike)
    double strike_shake      = 0.0;   // short jolt after each blade contact
    double prop_tip_h        = 100.0; // m, lowest blade tip above the ground
    double sim_time          = 0.0;   // s since the last start / respawn
    int    pos_ref           = -1;    // point DCS reports as position: -1 unknown, 0 model origin, 1 CG
    CombatDamage dmg;             // per-cell airframe integrity (index 0 = left, 1 = right)

    // Right wheel rotation animation (arg 103) & structural limits
    double right_wheel_phase = 0.0;
    double right_wheel_omega = 0.0;
    double g_load            = 1.0;
    double over_g_timer      = 0.0;
    double overspeed_timer   = 0.0;
    double flap_overspd_tmr  = 0.0;
    double gear_overspd_tmr  = 0.0;
    bool   wing_damaged      = false; // torn off by G or speed
    int    torn_wing         = -1;    // 0 left, 1 right
    bool   flaps_jammed      = false;
    bool   gear_damaged      = false;

    // Alarms for the cockpit (Systems/alarm_voice.lua), planned failures and fuel transfer
    bool   stall_warn        = false;
    bool   over_g_warn       = false;
    bool   overspeed_warn    = false;
    bool   eng_fire          = false; // engine shot through (combat damage only)
    bool   fail_hyd          = false;
    bool   fail_ap           = false;
    bool   fuel_xfr_off      = false;

    // Shake & diagnostics
    double shake_amp        = 0.0;
    double rock_phase       = 0.0;
    double last_cl          = 0.0;
    double last_cd          = 0.0;
    double last_stall_blend = 0.0;

    // Cockpit parameter API handles (optional, lazily initialized)
    cockpit_param_api param_api = {nullptr, nullptr, nullptr, nullptr, nullptr};
    bool   param_api_init   = false;
    void*  h_efm_ready      = nullptr;
    void*  h_ng             = nullptr;
    void*  h_torque         = nullptr;
    void*  h_bleed_loss     = nullptr;
    void*  h_drag_index     = nullptr;
    bool   drag_known       = false; // false: estimate the drag of the stores from the mass
    double drag_index       = 0.0;   // pylons and stores
    void*  h_ng_valid       = nullptr;
    void*  h_left_brake     = nullptr;
    void*  h_right_brake    = nullptr;
    void*  h_stick_pitch    = nullptr;
    void*  h_stick_roll     = nullptr;
    void*  h_rudder_pedal   = nullptr;
    void*  h_crew_seat      = nullptr;
    void*  h_crew_alarm     = nullptr;
    void*  h_crew_follow    = nullptr;
    void*  h_crew_ctl[4]    = {};    // throttle, pitch, roll, yaw of the player who flies
    void*  h_own_ctl[4]     = {};    // the same, of this PC
    bool   prop_broken_by_pilot = false; // rear seat: broken on the PC of the pilot
    void*  h_gear_target    = nullptr;
    void*  h_flaps_target   = nullptr;
    void*  h_eng_limit_warn = nullptr;
    void*  h_prop_reverse   = nullptr;
    void*  h_gear_damaged   = nullptr;
    void*  h_flaps_jammed   = nullptr;
    void*  h_wing_damaged   = nullptr;
    void*  h_stall_warn     = nullptr;
    void*  h_over_g         = nullptr;
    void*  h_overspeed      = nullptr;
    void*  h_g_load         = nullptr;
    void*  h_eng_damage     = nullptr;
    void*  h_prop_damage    = nullptr;
    void*  h_eng_fire       = nullptr;
    void*  h_fail_hyd       = nullptr;
    void*  h_fail_ap        = nullptr;
    void*  h_fuel_leak      = nullptr;
    void*  h_fuel_ext       = nullptr;
    void*  h_fuel_xfr_off   = nullptr;
    void*  h_mass           = nullptr;
    void*  h_ap_on          = nullptr;
    void*  h_ap_hdg         = nullptr;
    void*  h_ap_hdg_err     = nullptr;
    void*  h_ap_lat_active  = nullptr;
    void*  h_ap_lat_bank    = nullptr;
    void*  h_ap_gs_active   = nullptr;
    void*  h_ap_gs_pitch    = nullptr;
};

// Stick and pedals drawn for the player who does not fly. The commands of the other player come over the network in steps: a long movement is a
// ramp (rate limit in update_controls), but a small step ends at once and the stick trembles. Drawing only, not the flight.
struct DrawnControl {
    bool   ready = false;
    double held = 0.0, speed = 0.0, shown = 0.0;
    double update(double value, bool follow, double dt) {
        if (!follow || !ready) {
            ready = true; held = shown = value; speed = 0.0;
            return value;
        }
        const double DEAD_ZONE = 0.015;     // of the travel from the centre
        if (value > held + DEAD_ZONE) held = value - DEAD_ZONE;
        else if (value < held - DEAD_ZONE) held = value + DEAD_ZONE;
        // The faster the movement, the lighter the filter, so a long one is not late
        const double TWO_PI = 6.283185307179586;
        const double wanted = (held - shown) * TWO_PI * 1.2;
        speed += (wanted - speed) * (1.0 - std::exp(-dt * TWO_PI * 2.0));
        const double cutoff = std::min(8.0, 1.2 + 1.5 * std::fabs(speed));     // Hz
        shown += (held - shown) * (1.0 - std::exp(-dt * TWO_PI * cutoff));
        return shown;
    }
};
DrawnControl drawn_pitch, drawn_roll, drawn_rudder;

A29BState S;

double total_external_fuel();

void init_cockpit_params_if_needed() {
    if (S.param_api_init) return;
    HMODULE mod = GetModuleHandleA("CockpitBase.dll");
    if (!mod) return;
    S.param_api = ed_get_cockpit_param_api();
    if (S.param_api.pfn_ed_cockpit_get_parameter_handle) {
        auto get_h = S.param_api.pfn_ed_cockpit_get_parameter_handle;
        S.h_efm_ready      = get_h("EFM_READY");
        S.h_ng             = get_h("EFM_NG");
        S.h_ng_valid       = get_h("EFM_NG_VALID");
        S.h_torque         = get_h("EFM_TORQUE");
        S.h_bleed_loss     = get_h("ENG_BLEED_LOSS");  // engine.lua
        S.h_drag_index     = get_h("WPN_DRAG_INDEX");  // weapon_system_drag.lua: 0 = not known yet, else index + 1
        S.h_left_brake     = get_h("LEFT_BRAKE_PEDAL");
        S.h_right_brake    = get_h("RIGHT_BRAKE_PEDAL");
        S.h_stick_pitch    = get_h("EFM_STICK_PITCH");
        S.h_stick_roll     = get_h("EFM_STICK_ROLL");
        S.h_rudder_pedal   = get_h("EFM_RUDDER_PEDAL");
        S.h_crew_seat      = get_h("CREW_SEAT");       // crew.lua: 1 = this player is in the rear
        S.h_crew_alarm     = get_h("CREW_ALARM");      // alarm.lua: 0 = nothing from the pilot, else bits + 1
        S.h_crew_follow    = get_h("CREW_FOLLOW");     // crew_controls.lua: 1 = the other player flies
        const char* const CTL_IN[4]  = {"CREW_CTL_THROTTLE", "CREW_CTL_PITCH", "CREW_CTL_ROLL", "CREW_CTL_YAW"};
        const char* const CTL_OUT[4] = {"EFM_CTL_THROTTLE", "EFM_CTL_PITCH", "EFM_CTL_ROLL", "EFM_CTL_YAW"};
        for (int i = 0; i < 4; ++i) { S.h_crew_ctl[i] = get_h(CTL_IN[i]); S.h_own_ctl[i] = get_h(CTL_OUT[i]); }
        S.h_gear_target    = get_h("EFM_GEAR_TARGET");
        S.h_flaps_target   = get_h("EFM_FLAPS_TARGET");
        S.h_eng_limit_warn = get_h("EFM_ENG_LIMIT_WARN");
        S.h_prop_reverse   = get_h("EFM_PROP_REVERSE");
        S.h_gear_damaged   = get_h("EFM_GEAR_DAMAGED");
        S.h_flaps_jammed   = get_h("EFM_FLAPS_JAMMED");
        S.h_wing_damaged   = get_h("EFM_WING_DAMAGED");
        S.h_stall_warn     = get_h("EFM_STALL_WARN");
        S.h_over_g         = get_h("EFM_OVER_G");
        S.h_overspeed      = get_h("EFM_OVERSPEED");
        S.h_g_load         = get_h("EFM_G_LOAD");
        S.h_eng_damage     = get_h("EFM_ENG_DAMAGE");
        S.h_prop_damage    = get_h("EFM_PROP_DAMAGE");
        S.h_eng_fire       = get_h("EFM_ENG_FIRE");
        S.h_fail_hyd       = get_h("EFM_FAIL_HYD");
        S.h_fail_ap        = get_h("EFM_FAIL_AP");
        S.h_fuel_leak      = get_h("EFM_FUEL_LEAK");
        S.h_fuel_ext       = get_h("EFM_FUEL_EXT");
        S.h_fuel_xfr_off   = get_h("EFM_FUEL_XFR_OFF");
        S.h_mass           = get_h("EFM_MASS");
        S.h_ap_on          = get_h("AP_ON");
        S.h_ap_hdg         = get_h("AP_HDG");
        S.h_ap_hdg_err     = get_h("AP_HDG_ERR");
        S.h_ap_lat_active  = get_h("AP_LAT_ACTIVE");
        S.h_ap_lat_bank    = get_h("AP_LAT_BANK_DEG");
        S.h_ap_gs_active   = get_h("AP_GS_ACTIVE");
        S.h_ap_gs_pitch    = get_h("AP_GS_PITCH_DEG");
        S.param_api_init = true;
    }
}

// The rear PC runs its own flight model, which may miss the ground strike of the pilot's. DCS then draws the stopped propeller
// that comes over the network and the turning one of this DLL in turns.
void follow_pilot_propeller(bool rear, double crew_alarm) {
    constexpr int PROP_BROKEN = 128;    // CREW_ALARM in crew_sync_api.lua
    if (!rear || crew_alarm < 0.5) return;
    const bool broken = ((static_cast<int>(crew_alarm + 0.5) - 1) & PROP_BROKEN) != 0;
    if (broken) {
        S.prop_health = 0.0;
        S.eng_health  = std::min(S.eng_health, 0.10);
        S.prop_broken_by_pilot = true;
    } else if (S.prop_broken_by_pilot) {     // repaired
        S.prop_health = S.eng_health = 1.0;
        S.prop_broken_by_pilot = false;
    }
}

// ctl: throttle, pitch, roll, yaw. 0 = nothing received yet, else 1 + distance from the lower end of the travel
void follow_other_player(bool follow, const double (&ctl)[4]) {
    follow = follow && ctl[0] > 0.5 && ctl[1] > 0.5 && ctl[2] > 0.5 && ctl[3] > 0.5;
    if (follow) {
        S.crew_throttle = clamp(ctl[0] - 1.0, 0.0, 1.0);
        S.crew_pitch    = clamp(ctl[1] - 2.0, -1.0, 1.0);
        S.crew_roll     = clamp(ctl[2] - 2.0, -1.0, 1.0);
        S.crew_yaw      = clamp(ctl[3] - 2.0, -1.0, 1.0);
    } else if (S.crew_follow) {
        S.throttle_pickup = S.throttle_axis;
    }
    S.crew_follow = follow;
}

void sync_cockpit_params(double dt) {
    init_cockpit_params_if_needed();
    if (!S.param_api_init) return;
    if (S.param_api.pfn_ed_cockpit_update_parameter_with_number) {
        auto set_n = S.param_api.pfn_ed_cockpit_update_parameter_with_number;
        double seat = 0.0;
        if (S.h_crew_seat && S.param_api.pfn_ed_cockpit_parameter_value_to_number)
            S.param_api.pfn_ed_cockpit_parameter_value_to_number(S.h_crew_seat, seat, false);
        const bool rear = seat > 0.5;
        double crew_alarm = 0.0;
        if (S.h_crew_alarm && S.param_api.pfn_ed_cockpit_parameter_value_to_number)
            S.param_api.pfn_ed_cockpit_parameter_value_to_number(S.h_crew_alarm, crew_alarm, false);
        follow_pilot_propeller(rear, crew_alarm);
        double follow = 0.0, ctl[4] = {};
        if (S.param_api.pfn_ed_cockpit_parameter_value_to_number) {
            auto get = S.param_api.pfn_ed_cockpit_parameter_value_to_number;
            if (S.h_crew_follow) get(S.h_crew_follow, follow, false);
            for (int i = 0; i < 4; ++i) if (S.h_crew_ctl[i]) get(S.h_crew_ctl[i], ctl[i], false);
        }
        follow_other_player(follow > 0.5, ctl);
        const double own[4] = {S.throttle_cmd, S.pitch_input, S.roll_input, S.rudder_input};
        for (int i = 0; i < 4; ++i) if (S.h_own_ctl[i]) set_n(S.h_own_ctl[i], own[i]);
        if (S.h_efm_ready)      set_n(S.h_efm_ready,      1.0);
        if (S.h_ng)             set_n(S.h_ng,             S.ng_rel);
        if (S.h_ng_valid)       set_n(S.h_ng_valid,       1.0);
        if (S.h_torque)         set_n(S.h_torque,         S.torque_out);
        if (S.h_left_brake)     set_n(S.h_left_brake,     S.brake_left_eff * 2.0 - 1.0);
        if (S.h_right_brake)    set_n(S.h_right_brake,    S.brake_right_eff * 2.0 - 1.0);
        if (S.h_stick_pitch)    set_n(S.h_stick_pitch,    drawn_pitch.update(S.pitch_input, S.crew_follow, dt));
        if (S.h_stick_roll)     set_n(S.h_stick_roll,     drawn_roll.update(S.roll_input, S.crew_follow, dt));
        if (S.h_rudder_pedal)   set_n(S.h_rudder_pedal,   drawn_rudder.update(S.rudder_input, S.crew_follow, dt));
        if (S.h_gear_target)    set_n(S.h_gear_target,    S.gear_target);
        if (S.h_flaps_target)   set_n(S.h_flaps_target,   S.flaps_target);
        if (S.h_eng_limit_warn) set_n(S.h_eng_limit_warn, S.eng_limit_warn ? 1.0 : 0.0);
        if (S.h_prop_reverse)   set_n(S.h_prop_reverse,   S.prop_reverse   ? 1.0 : 0.0);
        if (S.h_gear_damaged)   set_n(S.h_gear_damaged,   S.gear_damaged   ? 1.0 : 0.0);
        if (S.h_flaps_jammed)   set_n(S.h_flaps_jammed,   S.flaps_jammed   ? 1.0 : 0.0);
        if (S.h_wing_damaged)   set_n(S.h_wing_damaged,   S.wing_damaged   ? 1.0 : 0.0);
        if (S.h_stall_warn)     set_n(S.h_stall_warn,     S.stall_warn     ? 1.0 : 0.0);
        if (S.h_over_g)         set_n(S.h_over_g,         S.over_g_warn    ? 1.0 : 0.0);
        if (S.h_overspeed)      set_n(S.h_overspeed,      S.overspeed_warn ? 1.0 : 0.0);
        if (S.h_g_load)         set_n(S.h_g_load,         S.g_load);
        if (S.h_eng_damage)     set_n(S.h_eng_damage,     1.0 - S.eng_health);
        if (S.h_prop_damage)    set_n(S.h_prop_damage,    1.0 - S.prop_health);
        if (S.h_eng_fire)       set_n(S.h_eng_fire,       S.eng_fire       ? 1.0 : 0.0);
        if (S.h_fail_hyd)       set_n(S.h_fail_hyd,       S.fail_hyd       ? 1.0 : 0.0);
        if (S.h_fail_ap)        set_n(S.h_fail_ap,        S.fail_ap        ? 1.0 : 0.0);
        if (S.h_fuel_leak)      set_n(S.h_fuel_leak,      std::min(S.dmg.tank[0], S.dmg.tank[1]) < 0.95 ? 1.0 : 0.0);
        if (S.h_mass)           set_n(S.h_mass,           S.mass);
        if (S.h_fuel_ext)       set_n(S.h_fuel_ext,       total_external_fuel());
    }
    if (S.param_api.pfn_ed_cockpit_parameter_value_to_number) {
        auto get_n = S.param_api.pfn_ed_cockpit_parameter_value_to_number;
        double drag_index_v = 0.0, bleed_v = 0.0;
        if (S.h_drag_index)    get_n(S.h_drag_index,    drag_index_v, false);
        if (S.h_bleed_loss)    get_n(S.h_bleed_loss,    bleed_v,    false);
        S.drag_known = drag_index_v >= 1.0;
        S.drag_index = clamp(drag_index_v - 1.0, 0.0, 400.0);
        S.bleed_loss = clamp(bleed_v, -10.0, 10.0);
        double ap_on_v = 0.0, ap_hdg_v = 0.0, hdg_err_v = 0.0;
        double lat_act_v = 0.0, lat_bank_v = 0.0, gs_act_v = 0.0, gs_pitch_v = 0.0;
        if (S.h_ap_on)         get_n(S.h_ap_on,         ap_on_v,    false);
        if (S.h_ap_hdg)        get_n(S.h_ap_hdg,        ap_hdg_v,   false);
        if (S.h_ap_hdg_err)    get_n(S.h_ap_hdg_err,    hdg_err_v,  false);
        if (S.h_ap_lat_active) get_n(S.h_ap_lat_active, lat_act_v,  false);
        if (S.h_ap_lat_bank)   get_n(S.h_ap_lat_bank,   lat_bank_v, false);
        if (S.h_ap_gs_active)  get_n(S.h_ap_gs_active,  gs_act_v,   false);
        if (S.h_ap_gs_pitch)   get_n(S.h_ap_gs_pitch,   gs_pitch_v, false);
        double xfr_off_v = 0.0;
        if (S.h_fuel_xfr_off)  get_n(S.h_fuel_xfr_off,  xfr_off_v,  false);
        S.fuel_xfr_off    = (xfr_off_v > 0.5);
        S.ap_hdg_hold     = (ap_on_v > 0.5 && ap_hdg_v > 0.5);
        S.ap_hdg_err_deg  = clamp(hdg_err_v, -180.0, 180.0);
        S.ap_lat_active   = (lat_act_v > 0.5);
        S.ap_lat_bank_deg = clamp(lat_bank_v, -25.0, 25.0);
        S.ap_gs_active    = (gs_act_v > 0.5);
        S.ap_gs_pitch_deg = clamp(gs_pitch_v, -10.0, 10.0);
    }
}

void reset_common_state() {
    S.ground_idle     = 1.0;
    S.force_body       = {0, 0, 0};
    S.moment_body      = {0, 0, 0};
    S.fuel_burned_step = 0.0;
    S.key_pitch        = 0;
    S.key_roll         = 0;
    S.key_rudder       = 0;
    S.key_throttle     = 0;
    S.throttle_rate    = 0.0;
    S.key_trim_pitch   = 0;
    S.key_trim_roll    = 0;
    S.key_trim_rudder  = 0;
    S.brake_key        = false;
    S.ap_att_hold       = false;
    S.ap_alt_hold       = false;
    S.ap_hdg_hold       = false;
    S.ap_lat_active     = false;
    S.ap_gs_active      = false;
    S.ap_override       = false;
    S.ap_hdg_err_deg    = 0.0;
    S.ap_lat_bank_deg   = 0.0;
    S.ap_gs_pitch_deg   = 0.0;
    S.ap_pitch_cmd_filt = 0.0;
    S.ap_roll_cmd_filt  = 0.0;
    S.prop_reverse      = false;
    S.prop_rev_pos      = 0.0;
    S.eng_overheat_tmr  = 0.0;
    S.eng_health        = 1.0;
    S.eng_limit_warn    = false;
    S.prop_health       = 1.0;
    S.strike_shake      = 0.0;
    S.prop_tip_h        = 100.0;
    S.sim_time          = 0.0;
    S.pos_ref           = -1;
    S.terrain_valid     = false;
    S.terrain_slope     = 0.0;
    S.dmg               = CombatDamage();
    S.right_wheel_phase = 0.0;
    S.right_wheel_omega = 0.0;
    S.g_load            = 1.0;
    S.over_g_timer      = 0.0;
    S.overspeed_timer   = 0.0;
    S.flap_overspd_tmr  = 0.0;
    S.gear_overspd_tmr  = 0.0;
    S.wing_damaged      = false;
    S.torn_wing         = -1;
    S.flaps_jammed      = false;
    S.gear_damaged      = false;
    S.stall_warn = S.over_g_warn = S.overspeed_warn = false;
    S.eng_fire = S.fail_hyd = S.fail_ap = S.fuel_xfr_off = false;
    S.shake_amp         = 0.0;
    S.prev_alpha_rad   = 0.0;
    S.prev_beta_rad    = 0.0;
    S.alpha_dot        = 0.0;
    S.beta_dot         = 0.0;
    S.alpha_dot_avg.reset();
    S.beta_dot_avg.reset();
}

double total_external_fuel() {
    double sum = 0.0;
    for (int i = 0; i < 8; ++i) sum += S.external_fuel[i];
    return sum;
}

bool has_any_fuel() {
    return S.unlimited_fuel || (S.internal_fuel > 0.1) || (!S.fuel_xfr_off && total_external_fuel() > 0.1);
}

// Propeller ground strike. The collision model has no blades, so DCS never reports this contact:
// the height of the lowest blade tip is computed from the aircraft attitude and the terrain height.
void update_prop_strike(double dt) {
    S.sim_time    += dt;
    S.strike_shake = std::max(0.0, S.strike_shake - 0.6 * dt);
    S.prop_tip_h   = 100.0;
    if (!S.terrain_valid) return;

    const double sp = std::sin(S.pitch_rad), cp = std::cos(S.pitch_rad), cr = std::cos(S.roll_rad);
    const double h  = S.pos_world.y - S.terrain_h;
    if (std::fabs(h) > 12.0) return;

    // The API does not say if the position is the model origin or the CG (0.55 m apart).
    // Standing on the wheels tells which: ~2.1-2.4 m for the origin, ~1.6-1.85 m for the CG.
    if (S.wow_left && S.wow_right && S.gear_pos > 0.98 && std::fabs(sp) < 0.2 && cr > 0.98) {
        const double stand = h / (cp * cr);
        if (stand > 1.92 && stand < 2.7)       S.pos_ref = 0;
        else if (stand > 1.3 && stand <= 1.92) S.pos_ref = 1;
    }
    // Terrain height is given under the aircraft centre: follow the slope up to the propeller
    const double vh = std::hypot(S.vel_world.x, S.vel_world.z);
    if (vh > 2.0 && S.vel_body.x > 0.0 && S.terrain_n.y > 0.7)
        S.terrain_slope = -(S.terrain_n.x * S.vel_world.x + S.terrain_n.z * S.vel_world.z) / (vh * S.terrain_n.y);

    // Until it is known: origin, or the more tolerant CG while the gear is down (no false strikes)
    const bool use_cg = (S.pos_ref == 1) || (S.pos_ref < 0 && S.gear_pos > 0.5);
    const double rx = PROP_HUB_X - (use_cg ? S.cg.x : 0.0);
    const double ry = PROP_HUB_Y - (use_cg ? S.cg.y : 0.0);
    S.prop_tip_h = h + rx * sp + ry * cp * cr - 0.5 * PROP_DIAMETER * std::fabs(cp)
                 - S.terrain_slope * rx * cp;

    // Deeper than the blade length + hub = not a real contact (spawn, tunnels, odd surfaces)
    const double depth = -S.prop_tip_h;
    if (depth < 0.02 || depth > 1.6 || S.immortal || S.sim_time < 1.0 || S.prop_health <= 0.0) return;

    const bool turning = (S.np_rpm > 300.0);
    if (!turning && S.tas_mps < 5.0) return; // stopped blade resting on the ground
    // Light brush (a few cm) wears the tips; 12 cm or more, or a long contact, breaks the blades
    S.prop_health  = (depth > 0.12) ? 0.0 : S.prop_health - dt * (1.0 + 40.0 * depth);
    S.strike_shake = std::max(S.strike_shake, 0.25);
    if (S.prop_health < 0.35) {
        S.prop_health  = 0.0;
        S.strike_shake = 0.60;
        if (turning) S.eng_health = std::min(S.eng_health, 0.10); // sudden stoppage destroys the engine
    }
}

// Part of the rated power that the engine can give: limited by altitude and temperature, helped a little by speed.
// The gas generator cannot follow the torque limit of 100 % (1.0) above a few thousand feet, or on a hot day.
double power_available() {
    const double l = std::log(clamp(S.pressure_pa / 101325.0, 0.15, 1.10));
    const double u = clamp((S.temperature_k - 288.15) / 100.0, -0.85, 0.50);
    const double table = std::exp(0.0386 + 1.1693 * l - 1.0891 * u - 1.1853 * u * u + 0.9823 * u * l - 0.2891 * l * l);
    const double ram   = std::pow(1.0 + 0.2 * S.mach * S.mach, 3.5) / PWR_SPEED_REF;
    return clamp(table * std::max(1.0, ram) - TQ_BLEED_POINT * S.bleed_loss, 0.05, 1.0);
}

void update_engine(double dt, double u_air) {
    // Handle fuel starvation
    if (!has_any_fuel()) {
        S.engine_running  = false;
        S.engine_starting = false;
    }

    // Target Ng% (matching Cockpits/Scripts/Systems/CMFD/eicas.lua torque curve:
    // Ng = 0.646 -> 0% TQ, Ng = 0.84 -> 10% TQ, Ng = 1.00 -> 100% TQ)
    double target_ng = 0.0;
    if (S.engine_running) {
        double thr = clamp(S.throttle_cmd, 0.0, 1.0);
        if (thr < 0.10) {
            target_ng = 0.646 + (thr / 0.10) * (0.840 - 0.646);
        } else {
            target_ng = 0.840 + ((thr - 0.10) / 0.90) * (1.000 - 0.840);
        }
    } else if (S.engine_starting) {
        target_ng = 0.646;
        if (S.ng_rel >= 0.62) {
            S.engine_running  = true;
            S.engine_starting = false;
        }
    } else {
        target_ng = 0.0;
    }

    // Spool rate (PT6A-68C free-turbine response: realistic ~18-24s cold-start spool-up)
    double spool_tau = S.engine_running ? ((target_ng > S.ng_rel) ? 1.15 : 1.35)
                                        : (S.engine_starting ? 7.5 : 5.0);
    double alpha_spool = 1.0 - std::exp(-dt / spool_tau);
    S.ng_rel += (target_ng - S.ng_rel) * alpha_spool;
    S.ng_rel = clamp(S.ng_rel, 0.0, 1.02);

    // Torque fraction (0..1) matching eicas.lua
    double tq_pct = 0.0;
    if (S.ng_rel > 0.646) {
        if (S.ng_rel < 0.840) {
            tq_pct = ((S.ng_rel - 0.646) / 0.194) * 0.10;
        } else {
            tq_pct = 0.10 + ((S.ng_rel - 0.840) / 0.160) * 0.90;
        }
    }
    S.torque_rel = clamp(tq_pct, 0.0, 1.05);

    // Propeller RPM (constant-speed governor: 1200 RPM idle, 2000 RPM flight)
    // Free-turbine inertia: blades begin turning slowly above ~14% Ng and accelerate
    // progressively so the 5-blade spin-up (and cutoff spin-down) is clearly visible.
    double target_np = 0.0;
    if (S.ng_rel > 0.14) {
        double idle_blend = clamp((S.ng_rel - 0.14) / 0.506, 0.0, 1.0);
        double prop_curve = std::pow(idle_blend, 2.4);
        double gov_blend  = clamp((S.ng_rel - 0.646) / 0.12, 0.0, 1.0);
        target_np = 1200.0 * prop_curve + 800.0 * gov_blend;
    }
    if (S.prop_health <= 0.0) {            // blades broken on the ground: stops in about 1 s
        target_np = 0.0;
        S.np_rpm  = std::max(0.0, S.np_rpm - 800.0 * dt);
    }
    double np_tau = (S.prop_health <= 0.0) ? 0.35 : (S.engine_running ? 0.8 : 3.2);
    if (!S.engine_running && !S.engine_starting && S.prop_health > 0.0 && S.np_rpm < 500.0) {
        // Last part of the shutdown: the free propeller coasts down on its own inertia. DCS ends
        // the blur at about 67 RPM, and the sharp blades then slow to a stop in about 10 s. It starts
        // below 500 RPM, where the windmilling drag has already ended, so forces do not change.
        S.np_rpm = std::max(0.0, S.np_rpm - (S.np_rpm / 7.5 + 3.0) * dt);
    } else {
        S.np_rpm += (target_np - S.np_rpm) * (1.0 - std::exp(-dt / np_tau));
    }
    S.prop_phase = std::fmod(S.prop_phase + (S.np_rpm / 60.0) * dt, 1.0);
    if (S.prop_phase < 0.0) S.prop_phase += 1.0;

    // Blade angle shown by DCS: the PT6A propeller feathers when the engine stops and leaves
    // feather once it runs. Matches the parked blades in Shapes/a-29b.EDM (80 deg), so the
    // change between the blurred and the parked propeller has no jump in blade angle.
    if (S.engine_running) S.prop_feather = std::max(0.0, S.prop_feather - dt / 3.0);
    else                  S.prop_feather = std::min(1.0, S.prop_feather + dt / 5.0);

    // Engine thermal / torque limit monitoring (continuous >98.5% TQ / >845 C ITT)
    if (S.engine_running && (S.torque_out > 0.985 || S.itt_c > 845.0)) {
        S.eng_overheat_tmr += dt;
        S.eng_limit_warn = (S.eng_overheat_tmr > 30.0);
        if (!S.immortal && S.eng_overheat_tmr > 180.0) {
            S.eng_health = std::max(0.35, S.eng_health - 0.008 * dt);
        }
    } else {
        S.eng_overheat_tmr = std::max(0.0, S.eng_overheat_tmr - 2.0 * dt);
        S.eng_limit_warn   = (S.eng_health < 0.85);
    }
    if (S.eng_health < 0.15) {
        S.engine_running  = false;
        S.engine_starting = false;
    }

    S.pwr_factor = power_available();
    S.torque_out = S.torque_rel * S.pwr_factor;
    double shaft_power = MAX_SHAFT_PWR * S.torque_out * S.eng_health;

    // Ground Beta / Reverse Pitch (auto-disengages if airborne)
    const bool any_wow = (S.wow_nose || S.wow_left || S.wow_right);
    if (!any_wow || !S.engine_running) S.prop_reverse = false;
    S.prop_rev_pos = clamp(S.prop_rev_pos + (S.prop_reverse ? dt : -dt) / PROP_REV_TIME, 0.0, 1.0);

    // Thrust from shaft power and propeller efficiency, with the induced velocity at low speed (16.8 kN static)
    double v_fwd = std::max(u_air, 0.0);
    const double blades = (S.prop_health > 0.0) ? (0.4 + 0.6 * S.prop_health) : 0.0; // bent or broken blades
    {
        double v_ind_low = 62.0 / (1.0 + (v_fwd / 35.0) * (v_fwd / 35.0));
        double v_eff_for_power = v_fwd + v_ind_low;
        // Flight idle still pushes a little at approach speed and only brakes near the maximum speed.
        // On the wheels the blades go flat (ground idle) and brake.
        S.ground_idle = move_toward(S.ground_idle, any_wow ? 1.0 : 0.0, dt / 1.0);
        double idle_power = 0.0, prop_idle_drag = 0.0;
        if (S.torque_rel < 0.15 && S.np_rpm > 500.0 && S.prop_health > 0.0) {
            const double idle_factor = (0.15 - S.torque_rel) / 0.15 * (1.0 - S.prop_feather);
            const double dq = DQ_PROP_IDLE + (DQ_PROP_GROUND - DQ_PROP_IDLE) * S.ground_idle;
            prop_idle_drag = 0.5 * S.rho * v_fwd * v_fwd * dq * idle_factor;
            if (S.engine_running) idle_power = IDLE_POWER * S.pwr_factor * idle_factor * (1.0 - S.ground_idle);
        }
        double thrust_raw = (shaft_power * PROP_ETA + idle_power * S.eng_health) / v_eff_for_power;

        // The thrust fades until the blades are flat, and only then builds up backwards
        const double forward = std::max(0.0, 1.0 - 2.0 * S.prop_rev_pos);
        const double reverse = std::max(0.0, 2.0 * S.prop_rev_pos - 1.0);
        S.thrust_n = thrust_raw * blades * forward - prop_idle_drag * (1.0 - reverse);
        if (reverse > 0.0 && any_wow && S.engine_running) {     // never pushes backwards in the air
            double rev_pwr = MAX_SHAFT_PWR * clamp(0.25 + 0.75 * S.torque_rel, 0.25, 1.0) * S.pwr_factor * S.eng_health;
            S.thrust_n -= reverse * 0.45 * blades * (rev_pwr * 0.84) / 62.0; // 1.8 kN at idle to 7.3 kN at full power
        }
    }

    // Drag of a propeller that no longer turns under power
    if (S.prop_health <= 0.0)   S.thrust_n -= 0.5 * S.rho * v_fwd * v_fwd * DQ_PROP_BROKEN;
    else if (!S.engine_running) S.thrust_n -= 0.5 * S.rho * v_fwd * v_fwd * DQ_PROP_FEATH * S.prop_feather;

    // Momentum theory slipstream velocity increment (bounded & physically accurate)
    double t_pos = std::max(S.thrust_n, 0.0);
    double rho_safe = std::max(S.rho, 0.15);
    S.slipstream_mps = std::sqrt(v_fwd * v_fwd + (2.0 * t_pos) / (rho_safe * PROP_DISK_AREA)) - v_fwd;

    // Fuel flow (kg/s): 0.034 at idle and 0.107 at full power at sea level. The idle part falls with the air pressure.
    if (S.ng_rel > 0.20) {
        S.fuel_flow_kgps = 0.0343 * clamp(S.pressure_pa / 101325.0, 0.1, 1.1) + 0.0733 * S.torque_out * std::pow(288.15 / clamp(S.temperature_k, 200.0, 330.0), 0.32);
    } else {
        S.fuel_flow_kgps = 0.0;
    }

    if (!S.unlimited_fuel && S.fuel_flow_kgps > 0.0) {
        double burned = S.fuel_flow_kgps * dt;
        // Burn external tanks first, then internal (FUEL TRANSFER switch OFF: internal only)
        double rem = burned;
        for (int i = 0; i < 8 && rem > 0.0 && !S.fuel_xfr_off; ++i) {
            if (S.external_fuel[i] > 0.0) {
                double take = std::min(S.external_fuel[i], rem);
                S.external_fuel[i] -= take;
                rem -= take;
            }
        }
        if (rem > 0.0) {
            double take = std::min(S.internal_fuel, rem);
            S.internal_fuel -= take;
            rem -= take;
        }
        S.fuel_burned_step += (burned - rem);
    }

    // Holed wing tanks: each side can drain at most its own half of the internal fuel.
    // Up to 2.5 kg/s from a destroyed tank, 4 kg/s when the inner wing itself is gone.
    if (!S.unlimited_fuel && !S.immortal) {
        for (int i = 0; i < 2; ++i) {
            const double rate = CombatDamage::gone(S.dmg.wing_in[i]) ? 4.0
                              : (S.dmg.tank[i] < 0.95 ? 2.5 * (1.0 - S.dmg.tank[i]) : 0.0);
            if (rate <= 0.0) continue;
            const double side_left = 0.5 * (S.internal_fuel + S.dmg.fuel_lost[0] + S.dmg.fuel_lost[1]) - S.dmg.fuel_lost[i];
            const double take = clamp(rate * dt, 0.0, std::max(0.0, std::min(side_left, S.internal_fuel)));
            S.internal_fuel    -= take;
            S.dmg.fuel_lost[i] += take;
            S.fuel_burned_step += take;
        }
    }

    // ITT / T5 temperature (C) — eicas.lua multiplies by 1.067; green < 860 C
    double oat_c = S.temperature_k - 273.15;
    double target_itt = oat_c;
    if (S.ng_rel > 0.15) {
        target_itt = 440.0 + 315.0 * S.torque_rel + 120.0 * clamp((0.646 - S.ng_rel) / 0.45, 0.0, 1.0);
    }
    S.itt_c += (target_itt - S.itt_c) * (1.0 - std::exp(-dt / 1.8));
}

void update_controls(double dt) {
    // Digital keyboard pitch/roll/rudder integration
    double target_pitch  = S.axis_pitch;
    double target_roll   = S.axis_roll;
    double target_rudder = S.axis_rudder;

    if (S.key_pitch != 0)  target_pitch  = clamp(S.pitch_input  + S.key_pitch  * 1.4 * dt, -1.0, 1.0);
    if (S.key_roll != 0)   target_roll   = clamp(S.roll_input   + S.key_roll   * 1.6 * dt, -1.0, 1.0);
    if (S.key_rudder != 0) target_rudder = clamp(S.rudder_input + S.key_rudder * 1.6 * dt, -1.0, 1.0);

    if (S.crew_follow) {
        S.throttle_cmd = move_toward(S.throttle_cmd, S.crew_throttle, 2.0 * dt);
    } else if (S.key_throttle != 0) {
        S.throttle_cmd = clamp(S.throttle_cmd + S.key_throttle * 0.45 * dt, 0.0, 1.0);
    } else if (std::fabs(S.throttle_rate) > 0.02) {
        S.throttle_cmd = clamp(S.throttle_cmd + S.throttle_rate * 0.45 * dt, 0.0, 1.0);
    }

    // Trim integration
    S.trim_pitch  = clamp(S.trim_pitch  + S.key_trim_pitch  * 0.18 * dt, -0.40, 0.40);
    S.trim_roll   = clamp(S.trim_roll   + S.key_trim_roll   * 0.18 * dt, -0.30, 0.30);
    S.trim_rudder = clamp(S.trim_rudder + S.key_trim_rudder * 0.18 * dt, -0.35, 0.35);

    // Autopilot (smooth attitude, altitude, HDG, NAV waypoint, and ILS APR/GS when engaged)
    double ap_pitch_target_cmd = 0.0;
    double ap_roll_target_cmd  = 0.0;
    if ((S.ap_att_hold || S.ap_alt_hold || S.ap_hdg_hold || S.ap_lat_active || S.ap_gs_active) && !S.ap_override && !S.fail_ap) {
        double desired_pitch = S.ap_target_pitch;
        if (S.ap_gs_active) {
            desired_pitch = S.ap_gs_pitch_deg * DEG2RAD;
        } else if (S.ap_alt_hold) {
            double alt_err = S.ap_target_alt - S.altitude_asl;
            double desired_vy = clamp(alt_err * 0.14, -7.0, 7.0);
            double vy_err = desired_vy - S.vel_world.y;
            desired_pitch = clamp(vy_err * 0.028, -10.0 * DEG2RAD, 10.0 * DEG2RAD);
        }
        // Subtle pitch compensation during banked turns so nose doesn't sag
        double bank_comp = 0.045 * (1.0 - std::cos(clamp(S.roll_rad, -45.0 * DEG2RAD, 45.0 * DEG2RAD)));
        double pitch_err = (desired_pitch + bank_comp) - S.pitch_rad;
        ap_pitch_target_cmd = clamp(pitch_err * 1.35 - S.omega_body.z * 1.15, -0.28, 0.28);

        double desired_roll = S.ap_target_roll;
        if (S.ap_lat_active) {
            desired_roll = S.ap_lat_bank_deg * DEG2RAD;
        } else if (S.ap_hdg_hold) {
            desired_roll = clamp(S.ap_hdg_err_deg * 1.2, -25.0, 25.0) * DEG2RAD;
        }
        // ALT alone holds only the altitude: the pilot keeps the roll axis, so heading is free.
        const bool roll_free = S.ap_alt_hold && !S.ap_lat_active && !S.ap_hdg_hold && !S.ap_gs_active;
        if (!roll_free) {
            double roll_err = desired_roll - S.roll_rad;
            ap_roll_target_cmd = clamp(roll_err * 1.05 - S.omega_body.x * 0.55, -0.28, 0.28);
        }
    }
    // Rate-limit AP servo authority so engaging ALT / HDG / RP is always silky-smooth (no abrupt pitch jerk)
    S.ap_pitch_cmd_filt = move_toward(S.ap_pitch_cmd_filt, ap_pitch_target_cmd, 0.45 * dt);
    S.ap_roll_cmd_filt  = move_toward(S.ap_roll_cmd_filt,  ap_roll_target_cmd,  0.65 * dt);
    const double ap_pitch_cmd = S.ap_pitch_cmd_filt;
    const double ap_roll_cmd  = S.ap_roll_cmd_filt;

    // Rate-limited mechanical control actuators (A-4E-C style: prevents harsh instant spikes)
    // Full throw (-1 to +1 = 2.0 units): ~0.35s pitch, ~0.28s roll, ~0.35s yaw
    // The controls of the other player already have his autopilot in them
    const double cmd_pitch  = S.crew_follow ? S.crew_pitch : clamp(target_pitch  + ap_pitch_cmd, -1.0, 1.0);
    const double cmd_roll   = S.crew_follow ? S.crew_roll  : clamp(target_roll   + ap_roll_cmd,  -1.0, 1.0);
    const double cmd_rudder = S.crew_follow ? S.crew_yaw   : clamp(target_rudder,                -1.0, 1.0);

    S.pitch_input  = move_toward(S.pitch_input,  cmd_pitch,  5.5 * dt);
    S.roll_input   = move_toward(S.roll_input,   cmd_roll,   7.0 * dt);
    S.rudder_input = move_toward(S.rudder_input, cmd_rudder, 5.5 * dt);

    // Gear, Flaps, Airbrake smooth transit (respecting overspeed jam damage)
    // Without hydraulics the gear only falls out, slowly, and the airbrake is blown closed
    if (S.fail_hyd) {
        if (S.gear_target < 0.5 && S.gear_pos > 0.0) S.gear_target = 1.0;
        S.airbrake_target = 0.0;
    }
    if (!S.gear_damaged)  S.gear_pos  = move_toward(S.gear_pos,  S.gear_target,  dt / (S.fail_hyd ? 9.0 : 4.5));
    if (!S.flaps_jammed)  S.flaps_pos = move_toward(S.flaps_pos, S.flaps_target, dt / 3.5);
    S.airbrake_pos = move_toward(S.airbrake_pos, S.airbrake_target, dt / 2.0);

    // Wheel brakes (differential + common + key + parking brake)
    double common_brk = std::max(S.brake_both, S.brake_key ? 1.0 : 0.0);
    if (S.parking_brake) common_brk = 1.0;
    const double brk_max = S.fail_hyd ? 0.6 : 1.0; // emergency accumulator only: weaker brakes
    S.brake_left_eff  = clamp(std::max(common_brk, S.brake_left_axis),  0.0, brk_max);
    S.brake_right_eff = clamp(std::max(common_brk, S.brake_right_axis), 0.0, brk_max);

    // Right main wheel rotation animation (arg 103 in Shapes/a-29b.EDM, radius = 0.2815 m)
    constexpr double MAIN_WHEEL_CIRC = 2.0 * PI * 0.2815;
    if (S.wow_right && S.gear_pos > 0.85) {
        S.right_wheel_omega = S.vel_body.x / MAIN_WHEEL_CIRC; // rev/s
    } else {
        S.right_wheel_omega = move_toward(S.right_wheel_omega, 0.0, 0.6 * dt);
    }
    S.right_wheel_phase = std::fmod(S.right_wheel_phase + S.right_wheel_omega * dt, 1.0);
    if (S.right_wheel_phase < 0.0) S.right_wheel_phase += 1.0;

    // Nose wheel steering: +/-40 deg at walking pace for tight turns, +/-20 deg from 16 kt, smoothly reduced above 35 kt
    double ground_speed = std::hypot(S.vel_body.x, S.vel_body.z);
    double nws_max  = 40.0 - 20.0 * smoothstep(2.0, 8.0, ground_speed);
    double nws_gain = 1.0 - 0.72 * smoothstep(15.0, 45.0, ground_speed);
    // In DCS suspension, positive wheel yaw turns wheel LEFT; right rudder (>0) turns RIGHT (<0)
    S.nws_angle_rad = -S.rudder_input * (nws_max * DEG2RAD) * nws_gain;

    // Sync cockpit animation, lever-sync, and AP HDG parameters
    sync_cockpit_params(dt);
}

void compute_aerodynamics(double dt) {
    // Airspeed vector in body axes (X fwd, Y up, Z right)
    const double u = S.vel_body.x - S.wind_body.x;
    const double v = S.vel_body.y - S.wind_body.y;
    const double w = S.vel_body.z - S.wind_body.z;

    const double V = std::sqrt(u * u + v * v + w * w);
    S.tas_mps = V;
    S.ias_mps = V * std::sqrt(std::max(S.rho, 0.05) / RHO_SL);
    S.mach    = V / std::max(S.speed_of_sound, 200.0);

    // Full 360-deg singularity-free Alpha & Beta (NO clamping/freezing at V -> 0!)
    const double V_safe = std::max(V, 0.05);
    const double alpha  = std::atan2(-v, u); // [-pi, +pi], positive when nose is above airflow
    const double beta   = std::asin(clamp(w / V_safe, -1.0, 1.0)); // [-pi/2, +pi/2], positive when sliding right

    // Filtered alpha_dot and beta_dot (A-4E-C MovingAverage + ground suppression)
    double d_alpha = alpha - S.prev_alpha_rad;
    if (d_alpha >  PI) d_alpha -= 2.0 * PI;
    if (d_alpha < -PI) d_alpha += 2.0 * PI;
    double d_beta = beta - S.prev_beta_rad;
    if (d_beta >  PI) d_beta -= 2.0 * PI;
    if (d_beta < -PI) d_beta += 2.0 * PI;

    const double dt_safe = std::max(dt, 0.001);
    double raw_adot = clamp(d_alpha / dt_safe, -10.0 * PI, 10.0 * PI);
    double raw_bdot = clamp(d_beta  / dt_safe, -10.0 * PI, 10.0 * PI);
    if ((S.wow_nose || S.wow_left || S.wow_right) && V < 25.0) {
        raw_adot = 0.0;
        raw_bdot = 0.0;
    }
    S.alpha_dot      = S.alpha_dot_avg.add(raw_adot);
    S.beta_dot       = S.beta_dot_avg.add(raw_bdot);
    S.prev_alpha_rad = alpha;
    S.prev_beta_rad  = beta;
    S.alpha_rad      = alpha;
    S.beta_rad       = beta;

    const double q = 0.5 * S.rho * V * V;

    // Tail dynamic pressure includes physically bounded prop slipstream
    const double u_tail = u + 0.42 * S.slipstream_mps;
    const double V_tail = std::sqrt(u_tail * u_tail + v * v + w * w);
    const double q_tail = 0.5 * S.rho * V_tail * V_tail;

    // Ground effect factor (smooth when h_agl < wingspan)
    const double ge = 1.0 - smoothstep(1.5, WING_SPAN, S.h_agl);
    const double ge_lift_mult = 1.0 + 0.12 * ge;
    const double ge_ind_mult  = 1.0 - 0.25 * ge;

    // -------------------------------------------------------------------------
    // 1. Lift & Drag (full 360-deg smooth stall & post-stall flat-plate model)
    // -------------------------------------------------------------------------
    // The buffet, the wing rock and the good control in the stall follow the EMB-314 flight test
    // (Flight International, March 2002). At 4,000 kg, engine idle: about 99 kt clean, 92 kt with flaps, 94 kt with gear and flaps.
    const double alpha_stall_pos = (STALL_A0 - STALL_FLAPS * S.flaps_pos - STALL_GEAR * S.gear_pos + STALL_BRAKE * S.airbrake_pos) * DEG2RAD;
    const double alpha_stall_neg = -13.5 * DEG2RAD;

    double stall_blend = 0.0;
    if (alpha >= 0.0) {
        stall_blend = smoothstep(alpha_stall_pos, alpha_stall_pos + STALL_W * DEG2RAD, alpha);
    } else {
        stall_blend = smoothstep(-alpha_stall_neg, -alpha_stall_neg + 7.5 * DEG2RAD, -alpha);
    }
    S.last_stall_blend = stall_blend;

    // Attached-flow CL (linear) + post-stall CL: plateau of ~1.0 just past the stall, then flat plate
    const double abs_alpha   = std::fabs(alpha);
    const double cl_attached = (0.19 + 5.05 * alpha + CL_FLAPS * S.flaps_pos) * ge_lift_mult;
    const double cl_post     = 1.05 * std::sin(2.0 * alpha)
                             * (1.0 + 0.45 * (1.0 - smoothstep(20.0 * DEG2RAD, 35.0 * DEG2RAD, abs_alpha)));
    const double CL          = cl_attached * (1.0 - stall_blend) + cl_post * stall_blend;

    // Drag of pylons and stores from their drag index. Until the cockpit gives it: estimated from the mass.
    const double clean_mass  = 3356.0 + S.internal_fuel;
    const double stores_mass = std::max(0.0, S.mass - clean_mass);
    const double cd_stores   = CD_INDEX * (DI_GUNS + (S.drag_known ? S.drag_index : 0.09 * std::min(stores_mass, 2000.0)));

    const double k_induced   = (1.0 / (PI * ASPECT_RATIO * OSWALD)) * ge_ind_mult;
    const double sin_a       = std::sin(alpha);
    const double cos_a       = std::cos(alpha);
    const double sin_b       = std::sin(beta);

    double cd_mach = 0.0;
    if (S.mach > 0.52) {
        double dm = S.mach - 0.52;
        cd_mach = 0.65 * dm * dm;
    }

    // Drag rise from airflow separation: starts before the stall and keeps growing through it
    const double sep    = clamp(abs_alpha - 10.0 * DEG2RAD, 0.0, 10.0 * DEG2RAD);
    const double cd_sep = CD_SEP * sep * sep;

    const double CD = CD_ZERO
                    + cd_stores
                    + k_induced * CL * CL
                    + cd_sep
                    + 1.25 * (sin_a * sin_a) * stall_blend
                    + 0.38 * (sin_b * sin_b)
                    + 0.055 * S.flaps_pos
                    + 0.032 * S.gear_pos
                    + CD_BRAKE * S.airbrake_pos
                    + cd_mach;

    S.last_cl = CL;
    S.last_cd = CD;

    // Side force coefficient (opposes rightward sideslip +w; right rudder pushes tail left -Fz)
    const double rudder_tot = clamp(S.rudder_input + S.trim_rudder, -1.2, 1.2);
    const double q_limit_rud = 1.0 - RUD_Q_LIMIT * smoothstep(4500.0, 14500.0, q);
    const double delta_r = rudder_tot * MAX_RUD_RAD * q_limit_rud * S.dmg.rudder_auth();
    const double CY = -(CY_BETA + CY_BETA2 * std::fabs(sin_b)) * sin_b - CY_DR * delta_r;

    // Exact 3D wind-to-body force projection (continuous through V = 0 and all 360 deg!)
    const double Lift = q * WING_AREA * CL;
    const double Drag = q * WING_AREA * CD;
    const double Side = q * WING_AREA * CY;

    // Unit airspeed vector (0 when V == 0, avoiding any 0/0 NaN)
    const double inv_V = (V > 0.05) ? (1.0 / V) : 0.0;
    const double vx_hat = u * inv_V;
    const double vy_hat = v * inv_V;
    const double vz_hat = w * inv_V;

    // Lift is perpendicular to airflow in body X-Y plane; Drag opposes airflow vector
    const double Fx_aero = Lift * sin_a - Drag * vx_hat;
    const double Fy_aero = Lift * cos_a - Drag * vy_hat;
    const double Fz_aero = Side         - Drag * vz_hat;

    // -------------------------------------------------------------------------
    // 2. Moments (Pitch Mz, Roll Mx, Yaw My) — right-handed DCS body frame
    //    +Mx = Right Wing Down | +My = Nose Left | +Mz = Nose Up
    //    Control derivatives are per RADIAN of surface deflection (A-4E-C style).
    // -------------------------------------------------------------------------
    const double V_damp_wing = std::max(V, 18.0);
    const double V_damp_tail = std::max(V_tail, 18.0);

    const double p_hat    = (S.omega_body.x * WING_SPAN)  / (2.0 * V_damp_wing);
    const double r_hat    = (-S.omega_body.y * WING_SPAN) / (2.0 * V_damp_tail); // aerospace r = yaw right (+), DCS wy = yaw left (+)
    const double q_hat    = (S.omega_body.z * WING_CHORD) / (2.0 * V_damp_tail);
    const double adot_hat = (S.alpha_dot    * WING_CHORD) / (2.0 * V_damp_tail);
    const double bdot_hat = (S.beta_dot     * WING_SPAN)  / (2.0 * V_damp_tail);

    const double elev_tot = clamp(S.pitch_input + S.trim_pitch, -1.15, 1.15);
    const double ail_tot  = clamp(S.roll_input  + S.trim_roll,  -1.15, 1.15);

    // Realistic mechanical stick-force / dynamic-pressure attenuation (q-limiting)
    // Above ~165 KCAS (q ~ 4500 Pa), manual elevator/rudder throw naturally stiffens
    const double q_limit_elev = 1.0 - 0.42 * smoothstep(4500.0, 14500.0, q);
    const double q_limit_ail  = 1.0 - 0.25 * smoothstep(6000.0, 15000.0, q);

    // Physical control surface deflections in RADIANS (scaled by combat damage integrity)
    const double delta_e = elev_tot   * MAX_ELEV_RAD * q_limit_elev * S.dmg.elevator_auth();
    const double delta_a = ail_tot    * MAX_AIL_RAD  * q_limit_ail  * S.dmg.aileron_auth();

    // --- PITCH MOMENT (Mz: positive = nose UP) ---
    // Static stability Cm_alpha < 0 (nose down when alpha > 0).
    // Cm_adot (A-4E-C style) + Cm_q provide planted, non-oscillatory pitch feel.
    // Losing the tailplane removes the static margin, most pitch damping and the tail downforce.
    const double tp           = S.dmg.tailplane();
    const double alpha_cm     = std::sin(alpha) * std::cos(alpha);
    const double cm_static    = 0.018 - 0.10 * (1.0 - tp) - (0.78 * tp - 0.12 * (1.0 - tp)) * alpha_cm - 0.32 * stall_blend * ((alpha >= 0.0) ? 1.0 : -1.0);
    const double cm_flaps     = -0.07 * S.flaps_pos;
    const double cm_damp      = (-18.0 * q_hat - 6.0 * adot_hat) * (0.12 + 0.88 * tp);
    const double cm_elev      =  0.88 * delta_e * (1.0 - 0.35 * stall_blend); // max ~0.31 rad*0.88 -> ~7G @ 250 kt

    double Mz = (q * WING_AREA * WING_CHORD) * (cm_static + cm_flaps)
              + (q_tail * WING_AREA * WING_CHORD) * (cm_damp + cm_elev)
              - 1400.0 * S.omega_body.z; // gentle low-speed rotational air resistance

    // --- ROLL MOMENT (Stability Axis Mx_stab: positive = right wing DOWN) ---
    // Cl_da = 0.175/rad * 0.349 rad = 0.061 -> steady roll rate ~150-165 deg/s @ 250 kt (real A-29B!)
    const double cl_beta = -0.095 * sin_b;
    double lift_l, lift_r, arm_l, arm_r;   // what is left of each half wing
    S.dmg.half_wing(0, lift_l, arm_l);
    S.dmg.half_wing(1, lift_r, arm_r);
    // A stalled wing loses most of its roll damping and rocks gently (about +-10 deg at 1 G)
    S.rock_phase = std::fmod(S.rock_phase + dt * 2.4 * clamp(V / 48.0, 0.5, 3.0), 200.0 * PI);
    const double cl_rock = ROCK * stall_blend * (std::sin(S.rock_phase) + 0.5 * std::sin(0.62 * S.rock_phase + 1.0));
    const double cl_p    = -0.56  * p_hat * (0.5 * (lift_l + lift_r)) * (1.0 - 0.6 * stall_blend);
    const double cl_r    =  0.11  * r_hat;
    const double cl_ail  =  0.175 * delta_a * (1.0 - 0.45 * stall_blend);
    const double cl_rud  =  0.018 * delta_r;

    // Subtle realistic prop torque reaction (CW prop from cockpit -> slight left roll tendency)
    const double prop_torque_roll = -0.14 * (S.torque_out * 4200.0) * (1.0 - 0.6 * smoothstep(30.0, 100.0, V));

    double Mx_stab = (q * WING_AREA * WING_SPAN) * (cl_beta + cl_p + cl_r + cl_ail + cl_rock)
                   + (q_tail * WING_AREA * WING_SPAN) * cl_rud;

    // --- YAW MOMENT (Stability Axis My_stab: positive = nose LEFT, negative = nose RIGHT) ---
    // NOTE: In aerospace notation, Cn > 0 is nose RIGHT. In DCS (+Y up), My = -Cn * q * S * b!
    // Cn_dr = 0.085/rad * 0.436 rad = 0.037 -> ~12-18 deg sideslip at full pedal, crisp damping!
    const double fin_k   = S.dmg.fin_area();  // no fin -> slightly unstable in yaw, little damping
    const double cn_beta =  (0.155 * fin_k - 0.035 * (1.0 - fin_k)) * sin_b;
    const double cn_r    = -0.48  * r_hat * (0.15 + 0.85 * fin_k);
    const double cn_bdot =  0.08  * bdot_hat * fin_k; // opposes rapid sideslip build-up (A-4E-C style)
    const double cn_p    = -0.022 * p_hat;
    const double cn_dr   =  CN_DR * delta_r;

    // P-factor (high AoA) + spiraling prop slipstream (takeoff roll & low-speed climb -> gentle left yaw +My)
    const double p_factor_my   = 0.06 * S.thrust_n * clamp(sin_a, 0.0, 0.5) * 0.45;
    const double slipstream_my = 0.22 * (S.torque_out * 4200.0) * (1.0 - 0.75 * smoothstep(25.0, 110.0, V));

    double My_stab = -(q * WING_AREA * WING_SPAN) * (cn_beta + cn_p)
                     -(q_tail * WING_AREA * WING_SPAN) * (cn_r + cn_bdot + cn_dr);

    // Rotate Roll & Yaw aerodynamic moments from Stability Axes to Body Axes:
    // DCS axes: +X fwd, +Y up, +Z right. With alpha > 0, x_stab = (cos a, -sin a), y_stab = (sin a, cos a)
    // => Mx = Mx_stab*cos(a) + My_stab*sin(a), My = My_stab*cos(a) - Mx_stab*sin(a)
    const double alpha_rot = clamp(alpha, -45.0 * DEG2RAD, 45.0 * DEG2RAD);
    const double cos_ar    = std::cos(alpha_rot);
    const double sin_ar    = std::sin(alpha_rot);

    double Mx = Mx_stab * cos_ar + My_stab * sin_ar
              + prop_torque_roll
              - 700.0 * S.omega_body.x;

    double My = My_stab * cos_ar - Mx_stab * sin_ar
              + p_factor_my + slipstream_my
              - 1800.0 * S.omega_body.y;

    // -------------------------------------------------------------------------
    // 3. Structural Limits (Real A-29B: +7.0/-3.5 G clean, +5.5/-2.5 G loaded,
    //    Vne ~350 KCAS, Vfe 180 KCAS, Vlo 150 KCAS) — progressive warning buffet then failure
    // -------------------------------------------------------------------------
    const double ias_kt = S.ias_mps * MPS2KT;
    S.g_load = Fy_aero / std::max(S.mass * 9.81, 1000.0);
    const bool   heavy       = stores_mass > 300.0;
    const double g_lim_pos   = heavy ? G_LIMIT_POS_HEAVY : G_LIMIT_POS;
    const double g_lim_neg   = heavy ? G_LIMIT_NEG_HEAVY : G_LIMIT_NEG;
    const double g_break_pos = heavy ? G_BREAK_POS_HEAVY : G_BREAK_POS;
    const double g_break_neg = heavy ? G_BREAK_NEG_HEAVY : G_BREAK_NEG;

    const bool over_g = (S.g_load > g_break_pos || S.g_load < g_break_neg);
    S.over_g_timer = over_g ? (S.over_g_timer + dt) : std::max(0.0, S.over_g_timer - 2.0 * dt);

    const bool over_vne = (ias_kt > VNE_BREAK_KT);
    S.overspeed_timer = over_vne ? (S.overspeed_timer + dt) : std::max(0.0, S.overspeed_timer - dt);

    const bool over_vfe = (S.flaps_pos > 0.25 && ias_kt > VFE_KT + 25.0);
    S.flap_overspd_tmr = over_vfe ? (S.flap_overspd_tmr + dt) : std::max(0.0, S.flap_overspd_tmr - dt);

    const bool over_vlo = (S.gear_pos > 0.25 && ias_kt > VLO_KT + 25.0);
    S.gear_overspd_tmr = over_vlo ? (S.gear_overspd_tmr + dt) : std::max(0.0, S.gear_overspd_tmr - dt);

    if (!S.immortal) {
        if (!S.wing_damaged && (S.over_g_timer > G_BREAK_TIME || S.overspeed_timer > 1.5)) {
            // Aileron adds lift on the wing that goes up: stick right loads the left wing (pulling),
            // and the right wing when pushing. Without aileron, the wing ahead in the sideslip.
            double left_load = (std::fabs(ail_tot) > 0.03) ? ail_tot : -S.beta_rad;
            if (S.g_load < 0.0) left_load = -left_load;
            S.torn_wing    = (left_load >= 0.0) ? 0 : 1;
            S.wing_damaged = true;
            // Same consequences as a wing shot off: lift, roll, drag, ailerons and fuel leak
            S.dmg.wing_in[S.torn_wing] = 0.0;
        }
        if (S.flap_overspd_tmr > 1.5)                         S.flaps_jammed = true;
        if (S.gear_overspd_tmr > 2.0)                         S.gear_damaged = true;
    }

    // Progressive warning buffet before structural failure
    const double g_warn    = smoothstep(g_lim_pos, g_break_pos, S.g_load)
                           + smoothstep(-g_lim_neg, -g_break_neg, -S.g_load);
    const double vne_warn  = smoothstep(VNE_KT, VNE_BREAK_KT, ias_kt);
    const double cfg_warn  = std::max(S.flaps_pos > 0.25 ? smoothstep(VFE_KT, VFE_KT + 25.0, ias_kt) : 0.0,
                                      S.gear_pos  > 0.25 ? smoothstep(VLO_KT, VLO_KT + 25.0, ias_kt) : 0.0);

    // Apply structural failure & combat wing damage aerodynamic consequences
    double fx_dmg = 0.0, fy_dmg = 0.0, mx_dmg = 0.0;
    double my_dmg = 0.0;
    const double lost = 1.0 - 0.5 * (lift_l + lift_r);  // 0.5 = one complete half wing gone
    if (lost > 1e-4) {
        fy_dmg -= lost * Fy_aero;
        // The surviving lift acts off-centre: each half carries 0.5*Fy_aero at its own arm.
        // +Mx = right wing down, so losing the right wing rolls right and vice versa.
        mx_dmg += 0.5 * Fy_aero * (arm_l - arm_r);
        // Torn structure / open skin drag. A holed wing yaws towards itself; once it is gone
        // only the drag of the surviving wing is left, so the yaw reverses (+My = nose left).
        const double drag = q * WING_AREA * 0.05;
        const double yaw_l = CombatDamage::gone(S.dmg.wing_in[0]) ? -0.4 : 1.0 - lift_l;
        const double yaw_r = CombatDamage::gone(S.dmg.wing_in[1]) ? -0.4 : 1.0 - lift_r;
        fx_dmg -= drag * 2.0 * lost;
        my_dmg += drag * 1.2 * (yaw_l - yaw_r);
    }
    if (S.flaps_jammed) {
        mx_dmg += 4500.0 * clamp(q / 3000.0, 0.2, 1.5);  // asymmetric flap jam roll
    }
    if (S.gear_damaged) {
        fx_dmg -= q * WING_AREA * 0.03;                  // damaged gear doors extra drag
    }

    // Stall, over-G, overspeed, and damage buffet / cockpit head shake
    // Buffet warns before the stall: ~6 kt above it at 1 G
    const double buffet_a = alpha_stall_pos - 0.5 * DEG2RAD;
    const double buffet = std::max(stall_blend, 0.6 * smoothstep(buffet_a - 1.2 * DEG2RAD, buffet_a + 0.8 * DEG2RAD, alpha))
                        * clamp(q / 3500.0, 0.0, 1.0);
    // Stall, over-G and speed alarms of the cockpit. The buffet comes first, the stall alarm about 5 kt before the stall.
    const double stall_alarm_a = alpha_stall_pos - (0.5 + 0.6 * S.flaps_pos) * DEG2RAD;
    const bool on_wheels = S.wow_nose || S.wow_left || S.wow_right;
    S.stall_warn     = !on_wheels && ias_kt > 40.0 && alpha > stall_alarm_a && alpha < 0.5 * PI;
    S.over_g_warn    = S.g_load > g_lim_pos || S.g_load < g_lim_neg;
    S.overspeed_warn = ias_kt > VNE_KT || (S.flaps_pos > 0.25 && ias_kt > VFE_KT + 5.0) || (S.gear_pos > 0.25 && ias_kt > VLO_KT + 5.0);

    S.shake_amp = clamp(
        0.012 * S.torque_rel
        + 0.14 * buffet
        + 0.03 * S.airbrake_pos * clamp(q / 8000.0, 0.0, 1.0)
        + 0.16 * g_warn
        + 0.20 * vne_warn
        + 0.10 * cfg_warn
        + (S.wing_damaged ? 0.22 : 0.0)
        + S.strike_shake
        + 0.35 * (1.0 - S.prop_health) * clamp(S.np_rpm / 2000.0, 0.0, 1.0)
        + 0.45 * lost * clamp(q / 3000.0, 0.0, 1.0),
        0.0, 0.45
    );

    // Total body forces & moments (Thrust along +X)
    S.force_body.x  = Fx_aero + S.thrust_n + fx_dmg;
    S.force_body.y  = Fy_aero + fy_dmg;
    S.force_body.z  = Fz_aero;

    S.moment_body.x = Mx + mx_dmg;
    S.moment_body.y = My + my_dmg;
    S.moment_body.z = Mz;
}

} // anonymous namespace

// =============================================================================
// DCS EFM Exported Callbacks
// =============================================================================

BOOL APIENTRY DllMain(HMODULE, DWORD, LPVOID) {
    return TRUE;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_add_local_force(double& x, double& y, double& z,
                                                    double& pos_x, double& pos_y, double& pos_z) {
    x = S.force_body.x;
    y = S.force_body.y;
    z = S.force_body.z;
    pos_x = S.cg.x;
    pos_y = S.cg.y;
    pos_z = S.cg.z;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_add_global_force(double& x, double& y, double& z,
                                                     double& pos_x, double& pos_y, double& pos_z) {
    x = y = z = pos_x = pos_y = pos_z = 0.0;
}

EXPORT_ED_FM_PHYSICS_IMP bool ed_fm_add_local_force_component(double&, double&, double&, double&, double&, double&) {
    return false;
}

EXPORT_ED_FM_PHYSICS_IMP bool ed_fm_add_global_force_component(double&, double&, double&, double&, double&, double&) {
    return false;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_add_local_moment(double& x, double& y, double& z) {
    x = S.moment_body.x;
    y = S.moment_body.y;
    z = S.moment_body.z;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_add_global_moment(double& x, double& y, double& z) {
    x = y = z = 0.0;
}

EXPORT_ED_FM_PHYSICS_IMP bool ed_fm_add_local_moment_component(double&, double&, double&) {
    return false;
}

EXPORT_ED_FM_PHYSICS_IMP bool ed_fm_add_global_moment_component(double&, double&, double&) {
    return false;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_simulate(double dt) {
    if (dt <= 0.0 || dt > 0.25) dt = 0.006;
    update_controls(dt);
    update_prop_strike(dt);
    update_engine(dt, S.vel_body.x - S.wind_body.x);
    compute_aerodynamics(dt);
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_surface(double h, double h_obj, unsigned,
                                                double nx, double ny, double nz) {
    S.terrain_h     = h;
    S.terrain_valid = true;
    S.terrain_n     = {nx, ny, nz};
    S.surface_h = std::max(h, h_obj);
    S.h_agl     = std::max(0.0, S.pos_world.y - S.surface_h);
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_atmosphere(double h, double t, double a, double ro, double p,
                                                   double, double, double) {
    S.altitude_asl   = h;
    S.temperature_k  = t;
    S.speed_of_sound = a;
    S.rho            = ro;
    S.pressure_pa    = p;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_clouds_density(const atmo_clouds_and_precipation&) {}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_current_mass_state(double mass,
                                                           double cx, double cy, double cz,
                                                           double, double, double) {
    S.mass = (mass > 100.0) ? mass : 3900.0;
    S.cg.x = cx;
    S.cg.y = cy;
    S.cg.z = cz;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_current_state(double, double, double,
                                                      double vx, double vy, double vz,
                                                      double px, double py, double pz,
                                                      double, double, double,
                                                      double, double, double,
                                                      double, double, double, double) {
    S.vel_world = {vx, vy, vz};
    S.pos_world = {px, py, pz};
    S.h_agl     = std::max(0.0, py - S.surface_h);
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_current_state_body_axis(double ax, double ay, double az,
                                                                double vx, double vy, double vz,
                                                                double wvx, double wvy, double wvz,
                                                                double, double, double,
                                                                double wx, double wy, double wz,
                                                                double yaw, double pitch, double roll,
                                                                double, double) {
    S.acc_body   = {ax, ay, az};
    S.vel_body   = {vx, vy, vz};
    S.wind_body  = {wvx, wvy, wvz};
    S.omega_body = {wx, wy, wz};
    S.yaw_rad    = yaw;
    S.pitch_rad  = pitch;
    S.roll_rad   = roll;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_command(int command, float value) {
    switch (command) {
        // Primary axes
        case CMD_AXIS_PITCH:
            S.axis_pitch = clamp(static_cast<double>(value), -1.0, 1.0);
            break;
        case CMD_AXIS_ROLL:
            S.axis_roll = clamp(static_cast<double>(value), -1.0, 1.0);
            break;
        case CMD_AXIS_RUDDER:
            S.axis_rudder = clamp(static_cast<double>(value), -1.0, 1.0);
            break;
        case CMD_AXIS_THROTTLE:
            // DCS throttle axis: +1 = idle, -1 = full power
            S.throttle_axis = clamp(0.5 * (-static_cast<double>(value) + 1.0), 0.0, 1.0);
            if (S.crew_follow) break;
            if (S.throttle_pickup >= 0.0 && std::fabs(S.throttle_axis - S.throttle_pickup) < 0.03) break;
            S.throttle_pickup = -1.0;
            S.throttle_cmd = S.throttle_axis;
            break;
        case CMD_AXIS_THROTTLE_RATE:
            // Stick forward (-1) = more power, centered = keep the throttle where it is
            S.throttle_rate = clamp(-static_cast<double>(value), -1.0, 1.0);
            break;

        // Wheel brake axes (-1..+1 -> 0..1)
        case CMD_AXIS_BRAKE_BOTH:
            S.brake_both = clamp(0.5 * (static_cast<double>(value) + 1.0), 0.0, 1.0);
            break;
        case CMD_AXIS_BRAKE_LEFT:
            S.brake_left_axis = clamp(0.5 * (static_cast<double>(value) + 1.0), 0.0, 1.0);
            break;
        case CMD_AXIS_BRAKE_RIGHT:
            S.brake_right_axis = clamp(0.5 * (static_cast<double>(value) + 1.0), 0.0, 1.0);
            break;
        case CMD_AXIS_AIRBRAKE_A29:
            S.airbrake_target = clamp(static_cast<double>(value), 0.0, 1.0);
            break;

        // Digital flight control keys
        case CMD_PITCH_DOWN_START:   S.key_pitch = -1; break;
        case CMD_PITCH_DOWN_STOP:    if (S.key_pitch < 0) S.key_pitch = 0; break;
        case CMD_PITCH_UP_START:     S.key_pitch =  1; break;
        case CMD_PITCH_UP_STOP:      if (S.key_pitch > 0) S.key_pitch = 0; break;
        case CMD_ROLL_LEFT_START:    S.key_roll  = -1; break;
        case CMD_ROLL_LEFT_STOP:     if (S.key_roll  < 0) S.key_roll  = 0; break;
        case CMD_ROLL_RIGHT_START:   S.key_roll  =  1; break;
        case CMD_ROLL_RIGHT_STOP:    if (S.key_roll  > 0) S.key_roll  = 0; break;
        case CMD_RUDDER_LEFT_START:  S.key_rudder = -1; break;
        case CMD_RUDDER_LEFT_STOP:   if (S.key_rudder < 0) S.key_rudder = 0; break;
        case CMD_RUDDER_RIGHT_START: S.key_rudder =  1; break;
        case CMD_RUDDER_RIGHT_STOP:  if (S.key_rudder > 0) S.key_rudder = 0; break;

        // Digital throttle
        case CMD_THROTTLE_INC:       S.key_throttle =  1; break;
        case CMD_THROTTLE_DEC:       S.key_throttle = -1; break;
        case CMD_THROTTLE_STOP:      S.key_throttle =  0; break;
        case CMD_AUT_INC_REGIME:     if (!S.crew_follow) S.throttle_cmd = clamp(S.throttle_cmd + 0.05, 0.0, 1.0); break;
        case CMD_AUT_DEC_REGIME:     if (!S.crew_follow) S.throttle_cmd = clamp(S.throttle_cmd - 0.05, 0.0, 1.0); break;

        // Trim
        case CMD_TRIM_UP:            S.key_trim_pitch  =  1; break;
        case CMD_TRIM_DOWN:          S.key_trim_pitch  = -1; break;
        case CMD_TRIM_LEFT:          S.key_trim_roll   = -1; break;
        case CMD_TRIM_RIGHT:         S.key_trim_roll   =  1; break;
        case CMD_TRIM_RUDDER_LEFT:   S.key_trim_rudder = -1; break;
        case CMD_TRIM_RUDDER_RIGHT:  S.key_trim_rudder =  1; break;
        case CMD_TRIM_STOP:
            S.key_trim_pitch = S.key_trim_roll = S.key_trim_rudder = 0;
            break;

        // Gear (WOW interlock prevents retraction on ground; extension always allowed)
        case CMD_GEAR_TOGGLE: {
            const bool wow = S.wow_nose || S.wow_left || S.wow_right;
            if (S.gear_target > 0.5) {
                if (!wow) S.gear_target = 0.0;
            } else {
                S.gear_target = 1.0;
            }
            break;
        }
        case CMD_GEAR_UP: {
            const bool wow = S.wow_nose || S.wow_left || S.wow_right;
            if (!wow) S.gear_target = 0.0;
            break;
        }
        case CMD_GEAR_DOWN:          S.gear_target = 1.0; break;

        // Flaps
        case CMD_FLAPS_TOGGLE:       S.flaps_target = (S.flaps_target > 0.5) ? 0.0 : 1.0; break;
        case CMD_FLAPS_ON:           S.flaps_target = 1.0; break;
        case CMD_FLAPS_OFF:          S.flaps_target = 0.0; break;

        // Airbrake
        case CMD_AIRBRAKE_TOGGLE:    S.airbrake_target = (S.airbrake_target > 0.5) ? 0.0 : 1.0; break;
        case CMD_AIRBRAKE_ON:        S.airbrake_target = 1.0; break;
        case CMD_AIRBRAKE_OFF:       S.airbrake_target = 0.0; break;

        // Wheel & Parking Brakes
        case CMD_WHEEL_BRAKE_ON:     S.brake_key = true;  break;
        case CMD_WHEEL_BRAKE_OFF:    S.brake_key = false; break;
        case CMD_PARKING_BRAKE:      S.parking_brake = (value > 0.5f) ? true : ((value < -0.5f || value == 0.0f) ? false : !S.parking_brake); break;

        // Engine Start / Stop
        case CMD_ENGINES_START:
        case CMD_LEFT_ENG_START:
            if (!S.engine_running && has_any_fuel()) S.engine_starting = true;
            break;
        case CMD_ENGINES_STOP:
        case CMD_LEFT_ENG_STOP:
            S.engine_running  = false;
            S.engine_starting = false;
            break;

        // Propeller Reverse / Beta Toggle (Ground only)
        case CMD_PROP_REVERSE: {
            const bool wow = S.wow_nose || S.wow_left || S.wow_right;
            if (wow && S.engine_running) S.prop_reverse = !S.prop_reverse;
            else S.prop_reverse = false;
            break;
        }

        // Autopilot
        case CMD_AP_ATT_HOLD:
            S.ap_att_hold     = true;
            S.ap_alt_hold     = false;
            S.ap_target_pitch = clamp(S.pitch_rad, -25.0 * DEG2RAD, 25.0 * DEG2RAD);
            S.ap_target_roll  = clamp(S.roll_rad,  -45.0 * DEG2RAD, 45.0 * DEG2RAD);
            break;
        case CMD_AP_ALT_HOLD:
            S.ap_alt_hold     = true;
            S.ap_att_hold     = true;
            S.ap_target_alt   = S.altitude_asl;
            S.ap_target_roll  = 0.0;
            break;
        case CMD_AP_CANCEL:
            S.ap_att_hold     = false;
            S.ap_alt_hold     = false;
            break;
        case CMD_AP_OVRD_ON:  S.ap_override = true;  break;
        case CMD_AP_OVRD_OFF: S.ap_override = false; break;

        default:
            break;
    }
}

EXPORT_ED_FM_PHYSICS_IMP bool ed_fm_change_mass(double& delta_mass,
                                                double& pos_x, double& pos_y, double& pos_z,
                                                double& moi_x, double& moi_y, double& moi_z) {
    if (S.fuel_burned_step > 0.01) {
        delta_mass = -S.fuel_burned_step;
        pos_x = S.cg.x;
        pos_y = S.cg.y;
        pos_z = 0.0;
        moi_x = moi_y = moi_z = 0.0;
        S.fuel_burned_step = 0.0;
        return true;
    }
    return false;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_internal_fuel(double fuel) {
    S.internal_fuel = clamp(fuel, 0.0, MAX_INT_FUEL);
}

EXPORT_ED_FM_PHYSICS_IMP double ed_fm_get_internal_fuel() {
    return S.internal_fuel;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_external_fuel(int station, double fuel, double, double, double) {
    if (station >= 0 && station < 8) {
        S.external_fuel[station] = std::max(0.0, fuel);
    }
}

EXPORT_ED_FM_PHYSICS_IMP double ed_fm_get_external_fuel() {
    return total_external_fuel();
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_refueling_add_fuel(double fuel) {
    S.internal_fuel = clamp(S.internal_fuel + fuel, 0.0, MAX_INT_FUEL);
}

// Strut positions for drawing only (args 1 nose, 6 left, 4 right). On the ground the DCS suspension moves
// them by +-0.015 (2 mm) many times per second; the drawn strut only follows when it leaves that band.
// Shapes/a-29b.EDM places the wheels and tires from these args. The suspension itself is not changed.
// DCS overwrites the arg named by arg_amortizer after this DLL sets it, so FM/config.lua gives DCS the
// unused args 901 / 906 / 904 and this DLL alone writes 1 / 6 / 4.
static float strut_raw[3] = {-1.0f, -1.0f, -1.0f}; // nose, left, right; -1 = no suspension data yet
static float steady_strut(int leg, float raw) {
    static const float STRUT_STEADY = 0.016f;
    static float drawn[3] = {};
    if (raw <= 0.0005f) drawn[leg] = 0.0f;
    else drawn[leg] = std::min(std::max(drawn[leg], raw - STRUT_STEADY), raw + STRUT_STEADY);
    return drawn[leg];
}

// Hides the wing torn off by G or speed. DCS does not know about it (ed_fm_pop_simulation_event is
// not used, it froze the game), so the damage arguments of the model are moved here.
static void draw_torn_wing(float* array, size_t size) {
    static const int ARGS[2][5] = {{225, 224, 223, 226, 227}, {215, 214, 213, 216, 217}}; // in, center, out, aileron, flap
    static int drawn = -1;
    if (size <= 227) return;
    if (drawn >= 0 && drawn != S.torn_wing) for (int arg : ARGS[drawn]) array[arg] = 0.0f; // repaired
    if (S.torn_wing >= 0) for (int arg : ARGS[S.torn_wing]) array[arg] = 1.0f;
    drawn = S.torn_wing;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_draw_args_v2(float* array, size_t size) {
    if (!array) return;
    draw_torn_wing(array, size);
    // Bent and broken blades (PROP_BENT in a-29b.EDM), shown in place of the parked ones once stopped
    const bool bent = S.prop_health <= 0.0 && S.np_rpm < 1.0;
    if (size > 450) array[450] = bent ? 1.0f : 0.0f;
    // One fixed angle, so the two players of the aircraft have the bent blades in the same place
    if (size > 407 && bent) array[407] = 0.0f;
    if (size > 6) {
        if (strut_raw[0] >= 0.0f) array[1] = steady_strut(0, strut_raw[0]);
        if (strut_raw[1] >= 0.0f) array[6] = steady_strut(1, strut_raw[1]);
        if (strut_raw[2] >= 0.0f) array[4] = steady_strut(2, strut_raw[2]);
    }
    // Landing gear posts
    if (size > 5) {
        array[0] = static_cast<float>(S.gear_pos); // nose gear
        array[3] = static_cast<float>(S.gear_pos); // right main gear
        array[5] = static_cast<float>(S.gear_pos); // left main gear
    }
    // Flaps (arg 9 is read by Cockpit/Scripts/Systems/flaps.lua for D_FLAPS_IND)
    if (size > 10) {
        array[9]  = static_cast<float>(S.flaps_pos);
        array[10] = static_cast<float>(S.flaps_pos);
    }
    // Ailerons, Elevators, Rudder
    if (size > 17) {
        const float ail  = static_cast<float>(clamp(S.roll_input   + S.trim_roll,   -1.0, 1.0));
        const float elev = static_cast<float>(clamp(S.pitch_input  + S.trim_pitch,  -1.0, 1.0));
        const float rud  = static_cast<float>(clamp(S.rudder_input + S.trim_rudder, -1.0, 1.0));
        array[11] =  ail;  // right aileron
        array[12] = -ail;  // left aileron
        array[15] =  elev; // right elevator
        array[16] =  elev; // left elevator
        array[17] = -rud;  // rudder
    }
    // Right main wheel rotation (arg 103 in Shapes/a-29b.EDM)
    if (size > 103) {
        array[103] = static_cast<float>(S.right_wheel_phase);
    }
    // Note: Do NOT overwrite arg 407 here while the propeller turns — DCS 3ARG_PROC_BLUR drives propeller
    // rotation/blur draw args automatically from ED_FM_PROPELLER_1_RPM / PITCH.
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_fc3_cockpit_draw_args_v2(float*, size_t) {}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_draw_args(EdDrawArgument* array, size_t size) {
    if (!array) return;
    if (size > 5) {
        array[0].f = static_cast<float>(S.gear_pos);
        array[3].f = static_cast<float>(S.gear_pos);
        array[5].f = static_cast<float>(S.gear_pos);
    }
    if (size > 17) {
        array[9].f  = static_cast<float>(S.flaps_pos);
        array[10].f = static_cast<float>(S.flaps_pos);
        array[11].f = static_cast<float>(S.roll_input);
        array[12].f = static_cast<float>(-S.roll_input);
        array[15].f = static_cast<float>(S.pitch_input);
        array[16].f = static_cast<float>(S.pitch_input);
        array[17].f = static_cast<float>(-S.rudder_input);
    }
    if (size > 103) {
        array[103].f = static_cast<float>(S.right_wheel_phase);
    }
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_fc3_cockpit_draw_args(EdDrawArgument*, size_t) {}

EXPORT_ED_FM_PHYSICS_IMP double ed_fm_get_shake_amplitude() {
    return S.shake_amp;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_configure(const char*) {
    S.param_api_init = false;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_release() {
    S.param_api_init = false;
    S.h_efm_ready    = nullptr;
    S.h_ng           = nullptr;
    S.h_ng_valid     = nullptr;
    S.h_torque = S.h_bleed_loss = S.h_drag_index = nullptr;
    S.h_left_brake   = nullptr;
    S.h_right_brake  = nullptr;
    S.h_stick_pitch  = nullptr;
    S.h_stick_roll   = nullptr;
    S.h_rudder_pedal = nullptr;
    S.h_crew_seat    = nullptr;
    S.h_crew_alarm   = S.h_crew_follow = nullptr;
    for (int i = 0; i < 4; ++i) S.h_crew_ctl[i] = S.h_own_ctl[i] = nullptr;
    S.crew_follow    = false;
    S.throttle_pickup = -1.0;
    drawn_pitch = drawn_roll = drawn_rudder = DrawnControl();
    S.h_gear_target    = nullptr;
    S.h_flaps_target   = nullptr;
    S.h_eng_limit_warn = nullptr;
    S.h_prop_reverse   = nullptr;
    S.h_stall_warn = S.h_over_g = S.h_overspeed = S.h_g_load = S.h_eng_damage = S.h_prop_damage = S.h_eng_fire = nullptr;
    S.h_fail_hyd = S.h_fail_ap = S.h_fuel_leak = S.h_fuel_ext = S.h_fuel_xfr_off = S.h_mass = nullptr;
    S.h_ap_on          = nullptr;
    S.h_ap_hdg         = nullptr;
    S.h_ap_hdg_err     = nullptr;
    S.h_ap_lat_active  = nullptr;
    S.h_ap_lat_bank    = nullptr;
    S.h_ap_gs_active   = nullptr;
    S.h_ap_gs_pitch    = nullptr;
}

EXPORT_ED_FM_PHYSICS_IMP double ed_fm_get_param(unsigned param_enum) {
    switch (param_enum) {
        // Engine #1 (PT6A-68C) — matched to Cockpit/Scripts/Systems/CMFD/eicas.lua
        case ED_FM_ENGINE_1_RPM:                  return S.np_rpm;
        case ED_FM_ENGINE_1_RELATED_RPM:          return S.np_rpm / 2000.0; // DCS multiplies it by Nominal_Fan_RPM (A-29B.lua) for the propeller blur (arg 475). Ng goes to the cockpit as EFM_NG
        case ED_FM_ENGINE_1_CORE_RPM:             return S.ng_rel * 30000.0;
        case ED_FM_ENGINE_1_CORE_RELATED_RPM:     return S.ng_rel;
        case ED_FM_ENGINE_1_THRUST:               return S.thrust_n;
        case ED_FM_ENGINE_1_RELATED_THRUST:       return S.torque_rel;
        case ED_FM_ENGINE_1_CORE_THRUST:          return S.thrust_n;
        case ED_FM_ENGINE_1_CORE_RELATED_THRUST:  return S.torque_rel;
        case ED_FM_PROPELLER_1_RPM:               return S.np_rpm * (2.0 * PI / 60.0); // rad/s for DCS 3ARG_PROC_BLUR
        case ED_FM_PROPELLER_1_PITCH: {           // radians for DCS 3ARG_PROC_BLUR
            const double normal = 23.0 + 35.0 * S.torque_rel;
            const double governed = normal + (-15.0 - normal) * S.prop_rev_pos;
            const double k = S.prop_feather * S.prop_feather * (3.0 - 2.0 * S.prop_feather);
            return (governed + (80.0 - governed) * k) * DEG2RAD; // 80 deg = prop_pitch_feather in A-29B.lua
        }
        case ED_FM_PROPELLER_1_INTEGRITY_FACTOR:  return S.prop_health;
        case ED_FM_ENGINE_1_TEMPERATURE:          return S.itt_c;
        case ED_FM_ENGINE_1_OIL_PRESSURE:         return S.engine_running ? 450000.0 : 0.0;
        case ED_FM_ENGINE_1_FUEL_FLOW:            return S.fuel_flow_kgps;
        case ED_FM_ENGINE_1_COMBUSTION:           return S.engine_running ? 1.0 : 0.0;
        case ED_FM_ENGINE_1_TORQUE:               return S.torque_out * 4200.0;
        case ED_FM_ENGINE_1_RELATIVE_TORQUE:      return S.torque_out;
        case ED_FM_ENGINE_1_OPERABILITY_FACTOR:   return 1.0;
        case ED_FM_ENGINE_1_FAN_PHASE:            return S.prop_phase * 2.0 * PI;
        case ED_FM_ENGINE_1_FLOW_SPEED:           return S.tas_mps + S.slipstream_mps;

        // Suspension: 0 = Nose, 1 = Left Main, 2 = Right Main
        case ED_FM_SUSPENSION_0_GEAR_POST_STATE:     return S.gear_pos;
        case ED_FM_SUSPENSION_0_UP_LOCK:             return (S.gear_pos < 0.02) ? 1.0 : 0.0;
        case ED_FM_SUSPENSION_0_DOWN_LOCK:           return (S.gear_pos > 0.98) ? 1.0 : 0.0;
        case ED_FM_SUSPENSION_0_WHEEL_YAW:           return S.nws_angle_rad;
        case ED_FM_SUSPENSION_0_WHEEL_SELF_ATTITUDE: return 0.0; // steered by NWS
        case ED_FM_SUSPENSION_0_RELATIVE_BRAKE_MOMENT: return 0.0;

        case ED_FM_SUSPENSION_1_GEAR_POST_STATE:     return S.gear_pos;
        case ED_FM_SUSPENSION_1_UP_LOCK:             return (S.gear_pos < 0.02) ? 1.0 : 0.0;
        case ED_FM_SUSPENSION_1_DOWN_LOCK:           return (S.gear_pos > 0.98) ? 1.0 : 0.0;
        case ED_FM_SUSPENSION_1_RELATIVE_BRAKE_MOMENT:
            return 0.15 * S.brake_left_eff + 0.85 * std::pow(S.brake_left_eff, 2.2);

        case ED_FM_SUSPENSION_2_GEAR_POST_STATE:     return S.gear_pos;
        case ED_FM_SUSPENSION_2_UP_LOCK:             return (S.gear_pos < 0.02) ? 1.0 : 0.0;
        case ED_FM_SUSPENSION_2_DOWN_LOCK:           return (S.gear_pos > 0.98) ? 1.0 : 0.0;
        case ED_FM_SUSPENSION_2_RELATIVE_BRAKE_MOMENT:
            return 0.15 * S.brake_right_eff + 0.85 * std::pow(S.brake_right_eff, 2.2);

        // Anti-skid & Fuel
        case ED_FM_ANTI_SKID_ENABLE:                 return 1.0;
        case ED_FM_FLOW_VELOCITY:                    return S.tas_mps + S.slipstream_mps;
        case ED_FM_FUEL_INTERNAL_FUEL:               return S.internal_fuel;
        case ED_FM_FUEL_TOTAL_FUEL:                  return S.internal_fuel + total_external_fuel();
        case ED_FM_FUEL_LOW_SIGNAL:                  return (S.internal_fuel < 100.0) ? 1.0 : 0.0;

        // Cockpit controls / base_data bridge
        case ED_FM_FC3_GEAR_HANDLE_POS:              return S.gear_target;
        case ED_FM_FC3_FLAPS_HANDLE_POS:             return S.flaps_pos;
        case ED_FM_FC3_SPEED_BRAKE_HANDLE_POS:       return S.airbrake_pos;
        case ED_FM_FC3_STICK_PITCH:                  return S.pitch_input;
        case ED_FM_FC3_STICK_ROLL:                   return S.roll_input;
        case ED_FM_FC3_RUDDER_PEDALS:                return S.rudder_input;
        case ED_FM_FC3_THROTTLE_LEFT:                return S.throttle_cmd;
        case ED_FM_FC3_WHEEL_BRAKE_LEFT:             return S.brake_left_eff;
        case ED_FM_FC3_WHEEL_BRAKE_RIGHT:            return S.brake_right_eff;
        case ED_FM_FC3_WHEEL_BRAKE_COMMAND_LEFT:     return S.brake_left_eff;
        case ED_FM_FC3_WHEEL_BRAKE_COMMAND_RIGHT:    return S.brake_right_eff;
        case ED_FM_FC3_AUTOPILOT_STATUS:             return (S.ap_att_hold || S.ap_alt_hold) ? 1.0 : 0.0;

        default:
            return 0.0;
    }
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_cold_start() {
    reset_common_state();
    S.engine_running  = false;
    S.engine_starting = false;
    S.ng_rel          = 0.0;
    S.np_rpm          = 0.0;
    S.prop_feather    = 1.0;
    S.throttle_cmd    = 0.0;
    S.gear_target     = 1.0;
    S.gear_pos        = 1.0;
    S.flaps_target    = 0.0;
    S.flaps_pos       = 0.0;
    S.airbrake_target = 0.0;
    S.airbrake_pos    = 0.0;
    S.parking_brake   = true;
    S.trim_pitch      = 0.0;
    S.trim_roll       = 0.0;
    S.trim_rudder     = 0.0;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_hot_start() {
    reset_common_state();
    S.engine_running  = true;
    S.engine_starting = false;
    S.ng_rel          = 0.646;
    S.np_rpm          = 1200.0;
    S.prop_feather    = 0.0;
    S.throttle_cmd    = 0.0;
    S.gear_target     = 1.0;
    S.gear_pos        = 1.0;
    S.flaps_target    = 0.0;
    S.flaps_pos       = 0.0;
    S.airbrake_target = 0.0;
    S.airbrake_pos    = 0.0;
    S.parking_brake   = false;
    S.trim_pitch      = 0.0;
    S.trim_roll       = 0.0;
    S.trim_rudder     = 0.0;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_hot_start_in_air() {
    reset_common_state();
    S.ground_idle     = 0.0;
    S.engine_running  = true;
    S.engine_starting = false;
    S.ng_rel          = 0.94;
    S.np_rpm          = 2000.0;
    S.prop_feather    = 0.0;
    S.throttle_cmd    = 0.72;
    S.gear_target     = 0.0;
    S.gear_pos        = 0.0;
    S.flaps_target    = 0.0;
    S.flaps_pos       = 0.0;
    S.airbrake_target = 0.0;
    S.airbrake_pos    = 0.0;
    S.parking_brake   = false;
    S.trim_pitch      = 0.0;
    S.trim_roll       = 0.0;
    S.trim_rudder     = 0.0;
}

EXPORT_ED_FM_PHYSICS_IMP bool ed_fm_enable_debug_info() {
    return false;
}

EXPORT_ED_FM_PHYSICS_IMP size_t ed_fm_debug_watch(int, char* buffer, size_t maxlen) {
    if (!buffer || maxlen == 0) return 0;
    int n = std::snprintf(
        buffer, maxlen,
        "A29B_EFM | KCAS:%5.1f KTAS:%5.1f M:%.2f | AoA:%5.1f AoS:%5.1f Stall:%.2f\n"
        "Ng:%5.1f%% Np:%4.0f TQ:%5.1f%% Thr:%6.0fN | wx:%5.1f wy:%5.1f wz:%5.1f\n"
        "Gear:%.1f Flap:%.1f Brk:%.1f | Trim P:%+.2f R:%+.2f Y:%+.2f",
        S.ias_mps * MPS2KT, S.tas_mps * MPS2KT, S.mach,
        S.alpha_rad * RAD2DEG, S.beta_rad * RAD2DEG, S.last_stall_blend,
        S.ng_rel * 100.0, S.np_rpm, S.torque_rel * 100.0, S.thrust_n,
        S.omega_body.x * RAD2DEG, S.omega_body.y * RAD2DEG, S.omega_body.z * RAD2DEG,
        S.gear_pos, S.flaps_pos, S.airbrake_pos,
        S.trim_pitch, S.trim_roll, S.trim_rudder
    );
    return (n > 0) ? static_cast<size_t>(n) : 0;
}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_plugin_data_install_path(const char*) {}
// Failures chosen in the mission editor (ids from the Failures table of A-29B.lua)
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_on_planned_failure(const char* id) {
    if (!id || S.immortal) return;
    if (!std::strcmp(id, "l_engine") || !std::strcmp(id, "r_engine")) S.eng_health = 0.0;
    else if (!std::strcmp(id, "hydro"))                               S.fail_hyd   = true;
    else if (!std::strcmp(id, "autopilot"))                           S.fail_ap    = true;
}
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_on_damage(int Element, double element_integrity_factor) {
    if (S.immortal) return;
    const double intf = clamp(element_integrity_factor, 0.0, 1.0);
    const auto hit = [intf](double& v) { v = std::min(v, intf); };
    switch (Element) {
        case 11: case 12: case 103: // Engine #1 (PT6A-68C)
            S.eng_health = std::min(S.eng_health, intf);
            if (intf < 0.3) S.eng_fire = true;
            break;
        // Cell numbers: Scripts/Aircrafts/_Common/Damage.lua (odd = left, even = right on the wings)
        case 35: hit(S.dmg.wing_in[0]);  break;
        case 36: hit(S.dmg.wing_in[1]);  break;
        case 27: case 29: hit(S.dmg.wing_mid[0]); break;
        case 28: case 30: hit(S.dmg.wing_mid[1]); break;
        case 23: hit(S.dmg.wing_out[0]); break;
        case 24: hit(S.dmg.wing_out[1]); break;
        case 25: hit(S.dmg.aileron[0]);  break;
        case 26: hit(S.dmg.aileron[1]);  break;
        case 31: case 37: hit(S.dmg.flap[0]); if (intf < 0.5) S.flaps_jammed = true; break;
        case 32: case 38: hit(S.dmg.flap[1]); if (intf < 0.5) S.flaps_jammed = true; break;
        case 45: case 47: hit(S.dmg.stab[0]); break;
        case 46: case 48: hit(S.dmg.stab[1]); break;
        case 49: case 51: hit(S.dmg.elevator[0]); break;
        case 50: case 52: hit(S.dmg.elevator[1]); break;
        case 39: case 40: case 43: hit(S.dmg.fin); break;
        case 53: case 54: hit(S.dmg.rudder); break;
        case 55: case 56: case 57: hit(S.dmg.tail); break; // either side broken = tail cone breaks off
        case 61: hit(S.dmg.tank[0]); break;
        case 62: hit(S.dmg.tank[1]); break;
        default:
            break;
    }
}
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_repair() {
    S.wing_damaged     = false;
    S.torn_wing        = -1;
    S.flaps_jammed     = false;
    S.gear_damaged     = false;
    S.over_g_timer     = 0.0;
    S.overspeed_timer  = 0.0;
    S.flap_overspd_tmr = 0.0;
    S.gear_overspd_tmr = 0.0;
    S.eng_overheat_tmr = 0.0;
    S.eng_health       = 1.0;
    S.prop_health      = 1.0;
    S.strike_shake     = 0.0;
    S.eng_limit_warn   = false;
    S.eng_fire         = false;
    S.fail_hyd         = false;
    S.fail_ap          = false;
    S.dmg              = CombatDamage();
}
EXPORT_ED_FM_PHYSICS_IMP bool ed_fm_need_to_be_repaired() {
    return S.wing_damaged || S.flaps_jammed || S.gear_damaged || S.fail_hyd || S.fail_ap
        || S.eng_health < 0.95 || S.prop_health < 0.95 || S.dmg.worst() < 0.95;
}
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_immortal(bool value) { S.immortal = value; }
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_unlimited_fuel(bool value) { S.unlimited_fuel = value; }
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_easy_flight(bool value) { S.easy_flight = value; }
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_property_numeric(const char*, float) {}
EXPORT_ED_FM_PHYSICS_IMP void ed_fm_set_property_string(const char*, const char*) {}

EXPORT_ED_FM_PHYSICS_IMP void ed_fm_suspension_feedback(int idx, const ed_fm_suspension_info* info) {
    if (!info) return;
    bool on_ground = (info->struct_compression > 0.001);
    if (idx >= 0 && idx < 3) strut_raw[idx] = static_cast<float>(clamp(info->struct_compression, 0.0, 1.0));
    if (idx == 0) S.wow_nose  = on_ground;
    if (idx == 1) S.wow_left  = on_ground;
    if (idx == 2) S.wow_right = on_ground;
}
