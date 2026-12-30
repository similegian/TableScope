import { TestBed } from '@angular/core/testing';

import { PollingService } from './polling.service';

describe('PollingService', () => {
  const refresh = vi.fn();
  let polling: PollingService;

  beforeEach(() => {
    vi.useFakeTimers();
    refresh.mockClear();
    polling = TestBed.inject(PollingService);
  });

  afterEach(() => {
    polling.stop();
    vi.useRealTimers();
  });

  it('counts down and refreshes at every interval', () => {
    polling.start(5, refresh);
    expect(polling.secondsUntilRefresh()).toBe(5);

    vi.advanceTimersByTime(4000);
    expect(polling.secondsUntilRefresh()).toBe(1);
    expect(refresh).not.toHaveBeenCalled();

    vi.advanceTimersByTime(1000);
    expect(polling.secondsUntilRefresh()).toBe(5);
    expect(refresh).toHaveBeenCalledTimes(1);

    vi.advanceTimersByTime(10_000);
    expect(refresh).toHaveBeenCalledTimes(3);
  });

  it('refreshes on time when the browser slows down timers in a hidden tab', () => {
    polling.start(30, refresh);
    // One tick after a minute without any
    vi.setSystemTime(Date.now() + 59_000);
    vi.advanceTimersByTime(1000);

    expect(refresh).toHaveBeenCalledTimes(1);
    expect(polling.secondsUntilRefresh()).toBe(30);
  });

  it('stops, and replaces the interval when started again', () => {
    polling.start(5, refresh);
    polling.start(10, refresh);
    vi.advanceTimersByTime(10_000);
    expect(refresh).toHaveBeenCalledTimes(1);

    polling.stop();
    vi.advanceTimersByTime(20_000);
    expect(refresh).toHaveBeenCalledTimes(1);
    expect(polling.secondsUntilRefresh()).toBeNull();
  });
});
