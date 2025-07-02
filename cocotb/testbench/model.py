class Model:
    """Simple model of the L1 instruction cache for verification."""
    def __init__(self):
        self.cache = {}
        self.valid = set()
    
    def fetch(self, addr):
        if addr in self.valid:
            return self.cache.get(addr, 0), True
        return 0, False
    
    def refill(self, addr, data):
        self.cache[addr] = data
        self.valid.add(addr)
    
    def invalidate(self, addr):
        if addr in self.valid:
            self.valid.remove(addr)