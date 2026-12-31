#pragma once
#include "NvnTypes.h"
namespace nvn {
// The owner decides when time is paused and how many steps can run per frame.
// Never carry a suspended application's entire wall clock interval into combat.
class StepClock {
    double carry = 0;

  public:
    void reset() { carry = 0; }
    void add(double seconds) {
        if (seconds > 0 && std::isfinite(seconds))
            carry += std::min(.25, seconds);
    }
    bool consume() {
        if (carry + 1.e-10 < Dt)
            return false;
        carry -= Dt;
        return true;
    }
    float alpha() const { return float(std::clamp(carry / Dt, 0., 1.)); }
};
} // namespace nvn
