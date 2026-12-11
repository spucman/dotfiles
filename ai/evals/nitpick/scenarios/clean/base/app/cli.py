import sys

from app.stats import summarize


def main(argv):
    values = [float(a) for a in argv[1:]]
    result = summarize(values)
    print('count=%d mean=%.2f max=%.2f' % (result['count'], result['mean'], result['max']))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
