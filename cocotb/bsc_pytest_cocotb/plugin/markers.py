from abc import ABC, abstractmethod

from ..data import DUTRecipe


class CocotbDUT(ABC):

    @classmethod
    @abstractmethod
    def recipe(cls) -> DUTRecipe:
        ...
