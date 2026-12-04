from kontiki.messaging import Messenger

from example import SERVICE_NAME
from example.delegate import Delegate


class Service:
    name = SERVICE_NAME
    delegate = Delegate()
    messenger = Messenger()
