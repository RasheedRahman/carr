from typing import Optional

from app.models import Customer, Driver, WalletTransaction


def _amount(value: float) -> float:
    return round(float(value), 2)


async def _record(
    user_type: str,
    user_id: str,
    amount: float,
    kind: str,
    description: str,
    balance_after: float,
    ride_id: Optional[str] = None,
) -> WalletTransaction:
    entry = WalletTransaction(
        user_type=user_type,
        user_id=user_id,
        amount=amount,
        kind=kind,
        description=description,
        balance_after=balance_after,
        ride_id=ride_id,
    )
    await entry.insert()
    return entry


async def adjust_customer_wallet(
    customer: Customer,
    amount: float,
    kind: str,
    description: str,
    ride_id: Optional[str] = None,
) -> float:
    customer.wallet_balance = _amount(customer.wallet_balance + amount)
    await customer.save()
    await _record(
        "customer",
        str(customer.id),
        _amount(amount),
        kind,
        description,
        customer.wallet_balance,
        ride_id,
    )
    return customer.wallet_balance


async def debit_customer_wallet(
    customer: Customer,
    amount: float,
    kind: str,
    description: str,
    ride_id: Optional[str] = None,
) -> bool:
    amount = _amount(amount)
    if amount <= 0:
        return True
    if customer.wallet_balance < amount:
        return False
    await adjust_customer_wallet(customer, -amount, kind, description, ride_id)
    return True


async def adjust_driver_wallet(
    driver: Driver,
    amount: float,
    kind: str,
    description: str,
    ride_id: Optional[str] = None,
) -> float:
    driver.wallet_balance = _amount(driver.wallet_balance + amount)
    await driver.save()
    await _record(
        "driver",
        str(driver.id),
        _amount(amount),
        kind,
        description,
        driver.wallet_balance,
        ride_id,
    )
    return driver.wallet_balance


async def record_driver_commission_due(
    driver: Driver,
    amount: float,
    ride_id: Optional[str] = None,
) -> None:
    amount = _amount(amount)
    if amount <= 0:
        return
    await _record(
        "driver",
        str(driver.id),
        -amount,
        "commission_due",
        f"Commission due for ride {ride_id}",
        driver.wallet_balance,
        ride_id,
    )


async def wallet_summary(user_type: str, user_id: str, balance: float) -> dict:
    entries = (
        await WalletTransaction.find(
            WalletTransaction.user_type == user_type,
            WalletTransaction.user_id == user_id,
        )
        .sort("-created_at")
        .limit(50)
        .to_list()
    )
    return {
        "balance": _amount(balance),
        "currency": "INR",
        "transactions": [
            {
                "id": str(entry.id),
                "amount": entry.amount,
                "kind": entry.kind,
                "description": entry.description,
                "balance_after": entry.balance_after,
                "ride_id": entry.ride_id,
                "created_at": entry.created_at,
            }
            for entry in entries
        ],
    }
