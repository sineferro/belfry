/* Allreduces one after the other until the file STOP is there, each checked, and a line for each half second: beat COUNT STOP */
#include <mpi.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char **argv)
{
	int me, all;
	MPI_Init(&argc, &argv);
	MPI_Comm_rank(MPI_COMM_WORLD, &me);
	MPI_Comm_size(MPI_COMM_WORLD, &all);
	int n = argc == 3 ? atoi(argv[1]) : 0;
	int64_t *mine = malloc(n * sizeof *mine), *sum = malloc(n * sizeof *sum);
	if (n < 1 || !mine || !sum) {
		fprintf(stderr, "usage: beat COUNT STOP\n");
		MPI_Abort(MPI_COMM_WORLD, 2);
	}

	double start = MPI_Wtime(), slice = start, longest = 0;
	int done = 0, stop = 0;
	for (int64_t round = 0; !stop; round++) {
		/* another sum in each round, so that an answer of the round before is seen */
		for (int i = 0; i < n; i++)
			mine[i] = i + round * (me + 1);
		double before = MPI_Wtime();
		MPI_Allreduce(mine, sum, n, MPI_INT64_T, MPI_SUM, MPI_COMM_WORLD);
		double now = MPI_Wtime();
		for (int i = 0; i < n; i++)
			if (sum[i] != (int64_t)i * all + round * all * (all + 1) / 2) {
				printf("wrong sum in round %lld\n", (long long)round);
				fflush(stdout);
				MPI_Abort(MPI_COMM_WORLD, 3);
			}
		done++;
		if (now - before > longest)
			longest = now - before;
		if (me == 0 && now - slice > 0.5) {
			printf("%7.2f s %6.0f allreduces/s, the longest took %5.0f ms\n", now - start, done / (now - slice), longest * 1e3);
			fflush(stdout);
			slice = now, done = 0, longest = 0;
			stop = access(argv[2], F_OK) == 0;
		}
		MPI_Bcast(&stop, 1, MPI_INT, 0, MPI_COMM_WORLD);
	}
	if (me == 0)
		printf("all sums were right, with %d ranks\n", all);
	MPI_Finalize();
	return 0;
}
