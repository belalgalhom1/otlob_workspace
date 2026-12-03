export class OtpRequestedEvent {
  constructor(
    public readonly contact: string,
    public readonly code: string,
    public readonly method: 'EMAIL' | 'SMS',
    public readonly purpose:
      | 'VERIFICATION'
      | 'PASSWORD_RESET'
      | 'EMAIL_CHANGE' = 'VERIFICATION',
  ) {}
}

export class EmailChangedAlertEvent {
  constructor(
    public readonly previousEmail: string,
    public readonly newEmail: string,
    public readonly googleUnlinked: boolean = false,
  ) {}
}
