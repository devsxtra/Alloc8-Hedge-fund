# 📖 Alloc8's Meowfi Protocol Smart Contracts

Welcome to the **Alloc8** audit pack.

Alloc8 is a **non-custodial smart account + liquidity management** protocol enabling users to delegate asset allocations through programmable policies, managed either manually or by automated agents.

This document covers all smart contracts to be reviewed.

---

## 🏗️ Contracts Overview(<i>Scope</i>)

| Contract | Purpose |
|:---|:---|
| `Modular4337Account.sol` | Modular smart account based on ERC-4337 with session/policy module architecture. |
| `Modular4337Factory.sol` | Factory for deterministic (CREATE2) deployment of Modular4337 accounts. |
| `Proxy.sol` | Immutable delegate proxy used by smart accounts. |
| `BasePositionManager.sol` | Abstract base with TWAP guards, treasury fee logic, and admin control for liquidity managers. |
| `CamelotPositionManager.sol` | Concrete implementation managing UniswapV3-style LP positions on Camelot V3 DEX. |
| `GlobalSessionPolicyModule.sol` | Module to allow agent to rebalance and auto compound positions. |


---

## 🧠 System Architecture

**Smart Accounts Layer:**
- ERC-4337 compliant Modular4337 accounts
- Global Policy module for customised validation logic compatible with ERC-6900
- Gas sponsorship via native deposit to EntryPoint and through Pimilco Paymaster
- Fallback to the owner signature if no module validates

**Liquidity Management Layer:**
- Beacon-proxy-based deployable liquidity managers
- Fee split between user and treasury on LP rewards
- Supports fee collection, burning LP positions
- TWAP (Time-Weighted Average Price) guard for volatile market protection and isCalm check

**Global Session Policy Module**
- Checks the allowed spenders for an account set by the owner
- Gives the agent the allowance to run userOperations on an account
- Checks the selectors and the allowed targets(to be constrained to our position managers and the swapper address).
- If an agent is compromised, then it allows the owner to update the agent address for all the connected accounts.

**Upgradeability:**
- Position Managers are upgradeable through the `UpgradeableBeacon`
- Accounts are immutable once deployed (except module upgrades)

---

## 🔒 Security Considerations

- **Access Control:**  
  The owner for all the contracts is set to be the Safe address and have a separate Safe for treasury

- **ERC-4337 Signature Validation:**  
  Supports validation via:
  - Whitelisted modules (Agent keys)
  - Fallback to EOA owner signature

- **Reentrancy Protection:**  
  All liquidity operations (`mintLiquidity`, `increaseLiquidity`, `rebalanceLiquidity`, etc.) are `nonReentrant`.

- **Volatility Protection:**  
  Only allows actions when the current pool tick is within a bounded range of TWAP (`onlyCalmPeriods` modifier).

- **Emergency Controls:**  
  Admins can `pause()`, `unpause()`, and `emergencyWithdraw()` from position managers.

- **Proxy Pattern:**  
  Minimal immutable delegate Proxy. No upgradeability for accounts. position Managers upgrade via Beacon.

---

## 📁 Folder Structure
  | Contract | Location |
  |:---|:---|
  |`Modular4337Account`| src/SmartAccount/Modular4337Account.sol |
  |`Modular4337Factory`| src/SmartAccount/Modular4337Factory.sol |
  |`CamelotPositionManager`| src/PositionManager/CamelotPositionManager.sol|
  |`BasePositionManager`| src/PositionManager/BasePositionManager.sol|
  |`GlobalSessionPolicyModule`| src/ValidationModule/GlobalSessionPolicyModule.sol|
  |`CamelotLiquidityBeacon`| src/PoolProxy/BeaconProxy.sol |
  
