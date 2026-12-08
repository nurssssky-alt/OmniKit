import os
import sys
sys.path.insert(0, os.path.dirname(__file__))
from fixture_route import redirect_fixture


def redirect(frame, bp_loc, internal_dict):
    return redirect_fixture(frame, '_omnikit_data', '_omnikit_compat_data')
