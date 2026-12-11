class RateTable:
    def __init__(self, loader):
        self._loader = loader
        self._rates = {}
        self._loaded = False

    def rate(self, currency):
        self._ensure_loaded()
        return self._rates[currency]

    def convert(self, cents, currency):
        return round(cents * self.rate(currency))

    def known_currencies(self):
        self._ensure_loaded()
        return sorted(self._rates)

    def reload(self):
        self._rates = self._loader()
        self._loaded = True

    def _ensure_loaded(self):
        if not self._loaded:
            self.reload()
