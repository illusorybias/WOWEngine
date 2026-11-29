### WOWEngine v1.60.11-beta.4 — WoW Forever (1.60.1 / Interface 16001)

* **Mail-System Recipe Routing Root-Cause Fix:** Removes early-skip/skill-gate branches in the mail-routing evaluator so Rare recipes and unowned "learn later" patterns queue properly when not already known or in bags/bank.
* **100% Blizzard TOS Compliant:** Visual guidance and manual user actions only—zero automated `SendMail()`, zero protected-function hooks, and zero `/run` or `/script` macro commands.