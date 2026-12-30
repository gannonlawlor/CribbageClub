/**
 * What the server's EmailAddress accepts, beyond `type="email"`: a dot in the
 * domain and at most 254 characters. Always asked for, because the server
 * requires it when email is turned on and accepts it when it isn't.
 */
export const signupEmailRules = {
  required: true,
  maxLength: 254,
  pattern: '[^@]+@[^@.]+([.][^@.]+)+',
  title: 'Enter a valid email address',
}
