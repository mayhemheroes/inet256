package fuzzInet256_client

import (
	fuzz "github.com/AdaLogics/go-fuzz-headers"

	inet256client "go.inet256.org/inet256/client/go"
	"go.inet256.org/inet256/src/inet256"
)

func mayhemit(bytes []byte) int {

	if len(bytes) > 10 {
		num := int(bytes[0])
		bytes = bytes[1:]
		fuzzConsumer := fuzz.NewConsumer(bytes)

		switch num {

		case 0:
			inet256.IDFromBytes(bytes)
			return 0

		case 1:
			inet256.ParseAddrBase64(bytes)
			return 0

		case 2:
			x, _ := fuzzConsumer.GetBytes()
			prefix, _ := fuzzConsumer.GetBytes()
			nbits, _ := fuzzConsumer.GetInt()

			inet256.HasPrefix(x, prefix, nbits)
			return 0

		default:
			fuzzString, _ := fuzzConsumer.GetString()

			inet256client.NewClient(fuzzString)
			return 0
		}
	}
	return 0
}

func Fuzz(data []byte) int {
	_ = mayhemit(data)
	return 0
}
