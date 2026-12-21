"""One definition of attendance, shared by every endpoint that reports a rate.

A record counts as attended when it is present or late. Approved leave (excused)
is left out of both sides of the ratio so it neither helps nor hurts, and absent
is the only status that counts against the student. Staff carry an extra
attended status (on duty) that is passed in by the caller.
"""

ATTENDED = ("present", "late")


def summarize(statuses, extra_attended=()):
    statuses = list(statuses)
    attended_statuses = tuple(ATTENDED) + tuple(extra_attended)
    attended = sum(1 for s in statuses if s in attended_statuses)
    late = sum(1 for s in statuses if s == "late")
    excused = sum(1 for s in statuses if s == "excused")
    absent = sum(1 for s in statuses if s == "absent")
    counted = attended + absent
    return {
        "total_marked": len(statuses),
        "attended": attended,
        "late": late,
        "excused": excused,
        "absent": absent,
        "attendance_rate_percent": round(attended / counted * 100, 1) if counted else None,
    }
