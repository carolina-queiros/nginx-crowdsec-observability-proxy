#!/usr/bin/env python3
import urllib.request
import urllib.error
import time

TARGET = 'http://localhost/api/login'

def run_test():
    print('[*] sending burst requests to trigger nginx rate limit & crowdsec ban...')
    for i in range(1, 35):
        try:
            req = urllib.request.Request(TARGET, method='POST')
            with urllib.request.urlopen(req, timeout=2) as resp:
                print(f'[{i}] status: {resp.status}')
        except urllib.error.HTTPError as e:
            print(f'[{i}] blocked/limited -> HTTP {e.code}')
        except Exception as err:
            print(f'[{i}] connection dropped by firewall: {err}')
        time.sleep(0.08)

if __name__ == '__main__':
    run_test()
