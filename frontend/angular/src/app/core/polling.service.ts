import { Injectable, signal } from '@angular/core';

/**
Asks for a refresh at an interval. The page that starts it has to stop it.
*/
@Injectable({
  providedIn: 'root'
})
export class PollingService {
  private readonly secondsUntilRefreshState = signal<number | null>(null);
  private timer: ReturnType<typeof setInterval> | undefined;

  // Null while polling is off
  public readonly secondsUntilRefresh = this.secondsUntilRefreshState.asReadonly();

  public start(intervalSeconds: number, refresh: () => void): void {
    this.stop();

    let refreshAt = Date.now() + intervalSeconds * 1000;
    this.secondsUntilRefreshState.set(intervalSeconds);
    this.timer = setInterval(() => {
      // Look at the clock instead of counting, because browsers slow down timers in hidden tabs
      let remainingSeconds = Math.round((refreshAt - Date.now()) / 1000);
      if (remainingSeconds <= 0) {
        refreshAt = Date.now() + intervalSeconds * 1000;
        remainingSeconds = intervalSeconds;
        refresh();
      }
      this.secondsUntilRefreshState.set(remainingSeconds);
    }, 1000);
  }

  public stop(): void {
    clearInterval(this.timer);
    this.secondsUntilRefreshState.set(null);
  }
}
