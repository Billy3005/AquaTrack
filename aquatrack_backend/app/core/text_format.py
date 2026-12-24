def format_ml(amount: float) -> str:
    """1300 -> "1.300 ml", as the app writes it."""
    return f"{round(amount):,} ml".replace(",", ".")
